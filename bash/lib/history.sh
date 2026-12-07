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
	tursodb --experimental-multiprocess-wal "$HISTDB" <<-EOD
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
	  tursodb --experimental-multiprocess-wal "$HISTDB" <<-EOD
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
  [[ "$CURRENT_THEME" = "DARK" ]] && export column_colour=0
  export id_column_colour=${column_colour:-7}
  export sql_query="SELECT COALESCE(command_id, '') || '   ' || COALESCE(command, '') || char(0) FROM command"
  export SQL_CMD="tursodb --experimental-multiprocess-wal -q -m list $HISTDB"
  local order_by="ORDER BY command_id desc"
  local initial_query="${READLINE_LINE:-}"

  preview_cmd() {
    tursodb --experimental-multiprocess-wal -m line $HISTDB \
      "SELECT
        cwd as dir,
        datetime(started, char(117,110,105,120,101,112,111,99,104)) as date,
        (ended - started) as time_taken,
        return as exit_code,
        command
      FROM command
      WHERE command_id=$@"
  }

  search_by_cmd() {
      $SQL_CMD "${sql_query} WHERE command LIKE '%$@%' ${order_by}" | sed -z 's/\n$//'
  }

  change_dir() {
    local target_dir=$($SQL_CMD "SELECT cwd FROM command WHERE command_id=$@")
    echo -e "0 NOREADLINE $target_dir"
  }

  point_in_time() {
    $SQL_CMD "WITH startTime AS (
        SELECT started FROM command WHERE command_id=$@
      ),
      win AS (
        SELECT command.command_id, command.command,
               ROW_NUMBER() OVER (ORDER BY command.started DESC, command.command_id DESC) AS pos
        FROM command, startTime
        WHERE command.started BETWEEN (startTime.started - 86400) AND (startTime.started + 86400)
      )
      SELECT COALESCE(command_id, '') || '   ' ||
             COALESCE((SELECT pos FROM win WHERE command_id=$@), '') || '   ' ||
             COALESCE(command, '') || char(0)
      FROM win ORDER BY pos;" |
    sed -z 's/\n$//' |
    fzf --sync --read0 --delimiter='   ' --with-nth=3.. --no-sort --scroll-off=999 --gap \
      --border --padding 1,1 \
      --border-label ' Point In Time ' \
      --bind "load:transform:echo pos\({2}\)" \
      --bind "enter:become:echo {3..} > /tmp/passfzfarg ; [[ -f '/tmp/passfzfarg' ]] && kill -1 $PPID > /dev/null 2>&1" \
      --preview-window 'bottom,10,wrap' \
      --preview "preview_cmd {1}"
  }

  export -f search_by_cmd
  export -f point_in_time
  export -f change_dir
  export -f preview_cmd

  local selected
  fzf --read0 --disabled --delimiter='   ' --with-nth=2.. --wrap-sign='' --gap \
    --input-label ' cd [CTRL-C]    accept [CR]    point-in-time [ALT-CR] ' \
    --query "$initial_query" \
    --bind "start:reload:search_by_cmd {q}" \
    --bind "change:reload:search_by_cmd {q}" \
    --bind "ctrl-c:become:change_dir {1}" \
    --bind "alt-enter:execute:point_in_time {1}" \
    --preview-window 'bottom,10,wrap' \
    --preview "preview_cmd {1}" \
    --bind "enter:become:echo {2..} > /tmp/passfzfarg"

  unset -f search_by_cmd
  unset -f point_in_time
  unset -f change_dir
  unset -f preview_cmd
  unset id_column_colour
  unset sql_query
  unset SQL_CMD

  if [[ -f "/tmp/passfzfarg" ]]; then
    selected=$(</tmp/passfzfarg)
    rm /tmp/passfzfarg
  fi

  if [[ "$(echo $selected | cut -d ' ' -f 2)" == "NOREADLINE" ]]; then
    local cd_path="$(echo "$selected" | cut -d ' ' -f 3-)"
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

  if [[ ! -f ${HISTDB} ]]; then
    __create_histdb
  fi
}
PROMPT_COMMAND+=(precmd_bash_history_sqlite)
