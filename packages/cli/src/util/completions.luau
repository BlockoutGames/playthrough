--!strict
-- `playthrough completions <shell>`: a script that completes commands and each command's options,
-- written from the same tables as the help so the two never drift apart.

local args = require("./args")

export type Command = { name: string, summary: string, options: { string } }

local completions = {}

completions.SHELLS = { "bash", "zsh", "fish", "powershell" }

local function flags(command: Command): { string }
	local list = {}
	for _, name in command.options do
		table.insert(list, `--{name}`)
	end
	table.insert(list, "--help")
	return list
end

local function names(commands: { Command }): { string }
	local list = {}
	for _, command in commands do
		table.insert(list, command.name)
	end
	return list
end

local function bash(commands: { Command }): string
	local cases = {}
	for _, command in commands do
		table.insert(cases, `    {command.name}) words="{table.concat(flags(command), " ")}" ;;`)
	end
	return table.concat({
		'# playthrough completions for bash: add `eval "$(playthrough completions bash)"` to ~/.bashrc',
		"_playthrough() {",
		'  local cur="${COMP_WORDS[COMP_CWORD]}" words=""',
		'  if [ "$COMP_CWORD" -eq 1 ]; then',
		`    words="{table.concat(names(commands), " ")} completions help --version --help"`,
		"  else",
		'    case "${COMP_WORDS[1]}" in',
		table.concat(cases, "\n"),
		"    esac",
		"  fi",
		'  COMPREPLY=($(compgen -W "$words" -- "$cur"))',
		"}",
		"complete -o default -F _playthrough playthrough",
		"",
	}, "\n")
end

local function zsh(commands: { Command }): string
	return '# playthrough completions for zsh: add `eval "$(playthrough completions zsh)"` to ~/.zshrc\n'
		.. "autoload -U +X bashcompinit && bashcompinit\n"
		.. string.gsub(bash(commands), "^[^\n]*\n", "")
end

local function fishText(text: string): string
	return "'" .. string.gsub(string.gsub(text, "\\", "\\\\"), "'", "\\'") .. "'"
end

local function fish(commands: { Command }): string
	local lines = {
		"# playthrough completions for fish: playthrough completions fish > ~/.config/fish/completions/playthrough.fish",
		"complete -c playthrough -n __fish_use_subcommand -f -a help -d 'Show the help'",
		"complete -c playthrough -n __fish_use_subcommand -f -a completions -d 'Print shell completions'",
		"complete -c playthrough -n '__fish_seen_subcommand_from completions' -f -a 'bash zsh fish powershell'",
	}
	for _, command in commands do
		table.insert(
			lines,
			`complete -c playthrough -n __fish_use_subcommand -f -a {command.name} -d {fishText(command.summary)}`
		)
		for _, name in command.options do
			for _, option in args.OPTIONS do
				if option.name == name then
					table.insert(
						lines,
						`complete -c playthrough -n '__fish_seen_subcommand_from {command.name}' -l {name}{if option.value
								and not option.optional
							then " -r"
							else ""} -d {fishText(option.description)}`
					)
				end
			end
		end
	end
	table.insert(lines, "")
	return table.concat(lines, "\n")
end

local function powershell(commands: { Command }): string
	local map = {}
	for _, command in commands do
		local quoted = {}
		for _, flag in flags(command) do
			table.insert(quoted, `'{flag}'`)
		end
		table.insert(map, `    '{command.name}' = @({table.concat(quoted, ", ")})`)
	end
	local quotedNames = {}
	for _, name in names(commands) do
		table.insert(quotedNames, `'{name}'`)
	end
	return table.concat({
		"# playthrough completions for PowerShell: add `playthrough completions powershell | Out-String | Invoke-Expression` to $PROFILE",
		"Register-ArgumentCompleter -Native -CommandName playthrough -ScriptBlock {",
		"  param($wordToComplete, $commandAst, $cursorPosition)",
		"  $map = @{",
		table.concat(map, "\n"),
		"  }",
		"  $words = @($commandAst.CommandElements | ForEach-Object { $_.ToString() })",
		"  if ($words.Count -lt 2 -or ($words.Count -eq 2 -and $wordToComplete)) {",
		`    $candidates = @({table.concat(quotedNames, ", ")}, 'completions', 'help', '--version', '--help')`,
		"  } else {",
		"    $candidates = $map[$words[1]]",
		"  }",
		'  $candidates | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {',
		"    [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)",
		"  }",
		"}",
		"",
	}, "\n")
end

function completions.script(shell: string, commands: { Command }): string?
	if shell == "bash" then
		return bash(commands)
	elseif shell == "zsh" then
		return zsh(commands)
	elseif shell == "fish" then
		return fish(commands)
	elseif shell == "powershell" or shell == "pwsh" then
		return powershell(commands)
	end
	return nil
end

return completions
