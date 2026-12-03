#!/usr/bin/env bash

export HISTDB="$HOME/.dbhist"

__quote_str() {
	local str
	local quoted
	str="$1"
	quoted="'$(echo "$str" | sed -e "s/'/''/g")'"
	echo "$quoted"
}

__create_histdb() {
	sqlite3 "$HISTDB" <<-EOD
	CREATE TABLE command (
		command_id INTEGER PRIMARY KEY,
		shell TEXT,
		command TEXT,
		cwd TEXT,
		return INTEGER,
		started INTEGER,
		ended INTEGER
	);
	EOD
}

precmd_bash_history_sqlite() {
  if [[ "$(builtin history -a /dev/stdout | wc -l)" != "0" && $LAST_COMMAND != "get-current-theme" ]]; then
	  sqlite3 "$HISTDB" <<-EOD
	  	INSERT INTO command (shell, command, cwd, started, ended, return)
	  	VALUES (
	  		'bash',
	  		$(__quote_str "$LAST_COMMAND"),
	  		$(__quote_str "$PWD"),
	  		$START_TIME,
        $END_TIME,
        $LAST_COMMAND_EXIT_CODE
	  	);
		EOD
  fi
}

shell_history_search() {
  local separator='   '
  [[ "$CURRENT_THEME" = "DARK" ]] && local column_colour=0
  local id_column_colour=${column_colour:-7}
  local sql_query="SELECT printf(\"%c[3%dm%s%c[0m\", char(27), $id_column_colour, command_id, char(27)), command FROM command"
  local sql_space_to_wildcard="sed 's/ /%/g'"
  local SQL_CMD="sqlite3 -ascii -separator '$separator' $HISTDB '$sql_query WHERE command LIKE "
  local order_by="ORDER BY command_id desc"
  local ascii_format="tr '\036' '\000'"
  local preview_query="sqlite3 -line $HISTDB \"SELECT \
           cwd as dir, \
           datetime(started, char(117,110,105,120,101,112,111,99,104)) as date, \
           (ended - started) as time_taken, \
           return as exit_code, \
           command \
         FROM command \
         WHERE command_id="
  local initial_query="${READLINE_LINE:-}"
  initial_query="$(echo $initial_query | sed -e "s/ /\\\ /g")"
  local selected=$(sqlite3 $HISTDB \
    -ascii -separator "$separator" \
    "$sql_query $order_by;" | \
    $ascii_format | \
    fzf \
      --read0 --disabled --wrap-sign='' --gap \
      --query "$initial_query" \
      --input-label ' cd [CTRL-C]    accept [CR]    point-in-time [ALT-CR] ' \
      --bind "start:reload:$SQL_CMD\"%{q}%\" $order_by' | $ascii_format" \
      --bind "change:reload:$SQL_CMD\"%{q}%\" $order_by' | $ascii_format" \
      --bind "ctrl-c:become(echo -e '0 NOREADLINE sqlite3 $HISTDB \"SELECT cwd FROM command WHERE command_id={1}\"')" \
      --bind "alt-enter:execute:sqlite3 $HISTDB -ascii -separator '   ' \"WITH startTime AS (
              SELECT started FROM command WHERE command_id={1}
            ),
            win AS (
              SELECT command.command_id, command.command,
                     ROW_NUMBER() OVER (ORDER BY command.started DESC, command.command_id DESC) AS pos
              FROM command, startTime
              WHERE command.started BETWEEN (startTime.started - 86400) AND (startTime.started + 86400)
            )
            SELECT command_id,
                   (SELECT pos FROM win WHERE command_id={1}) AS target_pos,
                   command
            FROM win ORDER BY pos;\" |
            tr '\036' '\000' |
            fzf --sync --read0 --delimiter='   ' --with-nth=3.. --no-sort --scroll-off=999 --gap \
              --border --padding 1,1 \
              --border-label ' Point In Time ' \
              --bind \"load:transform:echo pos\(\{2}\)\" \
              --bind \"enter:become:echo \{3..} > /tmp/passfzfarg ; [[ -f '/tmp/passfzfarg' ]] && kill -1 $BASHPID > /dev/null 2>&1\" \
              --preview-window 'bottom,10,wrap' \
              --preview '$preview_query\{1}\"'" \
      --preview-window 'bottom,10,wrap' \
      --preview "$preview_query{1}\"" | \
    cut -f 2- -d ' ' | \
    sed 's/^[[:space:]]*//'
  )
  if [[ -f "/tmp/passfzfarg" ]]; then
    selected=$(</tmp/passfzfarg)
    rm /tmp/passfzfarg
  fi

  if [[ "$(echo $selected | cut -d ' ' -f 1)" == "NOREADLINE" ]]; then
    local cd_sql_query="$(echo "$selected" | cut -d ' ' -f 2-)"
    local cd_path="$(eval "$cd_sql_query")"
    if [[ -d "$cd_path" ]]; then
      cd "$cd_path" && l
      NOREADLINE=""
      return
    else
      echo "Directory not found: $cd_path"
    fi
    return
  else
    READLINE_LINE="$selected"
    READLINE_POINT=${#selected}
  fi
}

if [[ ! -f ${HISTDB} ]]; then
  __create_histdb
fi

PROMPT_COMMAND+=(precmd_bash_history_sqlite)
