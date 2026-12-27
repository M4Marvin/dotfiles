use std/util "path add"

path add ($env.HOME | path join ".cargo" "bin")
path add ($env.HOME | path join ".bun" "bin")
path add ($env.HOME | path join ".opencode" "bin")
path add ($env.HOME | path join ".grok" "bin")
path add ($env.HOME | path join ".local" "bin")

if $nu.os-info.name == "macos" {
    path add "/opt/homebrew/bin"
    path add "/opt/homebrew/sbin"
    path add ($env.HOME | path join "Library" "pnpm" "bin")
}

# Generated per machine (see README): starship.nu, zoxide.nu, atuin.nu, carapace.nu.
source ($nu.default-config-dir | path join "catppuccin_mocha.nu")
source ($nu.default-config-dir | path join "starship.nu")
source ($nu.default-config-dir | path join "zoxide.nu")
source ($nu.default-config-dir | path join "atuin.nu")

$env.CARAPACE_BRIDGES = 'zsh,fish,bash,inshellisense'
source ($nu.default-config-dir | path join "carapace.nu")

$env.config.completions.external = {
    enable: true
    max_results: 100
}

# NoteBrain completions (also restores the carapace completer for other commands)
source ($nu.default-config-dir | path join notebrain.nu)

use ($nu.default-config-dir | path join mise.nu)

# mise.nu sets a snapshot PATH (no ~/.local/bin) and its pre-prompt hook
# rebuilds PATH from __MISE_ORIG_PATH — include ~/.local/bin and Blood shims
# in both so background agents and nu startup resolve the same PATH.
let blood_shims = ($env.HOME | path join ".blood" "shims")
if "__MISE_ORIG_PATH" in $env {
    $env.__MISE_ORIG_PATH = ($env.__MISE_ORIG_PATH | split row (char esep) | prepend ($env.HOME | path join ".local" "bin") | prepend $blood_shims | uniq | str join (char esep))
}
path add ($env.HOME | path join ".local" "bin")

alias ll = eza -l
alias la = eza -a
alias lla = eza -la
alias lt = eza --tree
alias cat = bat --style=plain --paging=never

# nu has a built-in du; route du through the external Blood shim on PATH.
def --wrapped du [...args] { ^du ...$args }

def --env y [...args] {
	let tmp = (mktemp -t "yazi-cwd.XXXXXX")
	^yazi ...$args --cwd-file $tmp
	let cwd = (open $tmp)
	if $cwd != $env.PWD and ($cwd | path exists) {
		cd $cwd
	}
	rm -fp $tmp
}

$env.BAT_THEME = "Catppuccin Mocha"
$env.EZA_CONFIG_DIR = ($env.HOME | path join ".config" "eza")

$env.EDITOR = "nvim"

if $nu.os-info.name == "macos" {
    alias open = ^open
    alias nu-open = open
}

$env.config.show_banner = false
$env.config.buffer_editor = "nvim"

# Shared interactive features (Nushell 0.118+).
$env.config.use_kitty_protocol = true
$env.config.auto_pairs.enable = true
$env.config.completions.algorithm = "fuzzy"
$env.config.completions.sort = "smart"
$env.config.completions.case_sensitive = false
$env.config.completions.quick = true
$env.config.completions.partial = true
$env.config.completions.persistent_menus = true
$env.config.cursor_shape.emacs = "blink_block"
$env.config.cursor_shape.vi_insert = "blink_line"
$env.config.cursor_shape.vi_normal = "block"
$env.config.cursor_shape.vi_visual = "block"
$env.config.cursor_shape.helix_insert = "blink_line"
$env.config.cursor_shape.helix_normal = "block"
$env.config.cursor_shape.helix_select = "block"

$env.config.hooks.pre_prompt = ($env.config.hooks.pre_prompt | default [])
$env.config.hooks.pre_prompt = ($env.config.hooks.pre_prompt | append {
    condition: {|| $env.LAST_EXIT_CODE != 0 and $env.LAST_EXIT_CODE != null }
    code: {||
        let sound = ($nu.default-config-dir | path join "sounds" "faaah.mp3")
        job spawn {
            if $nu.os-info.name == "macos" {
                ^afplay -v 0.4 $sound
            } else {
                ^paplay --volume=26214 $sound
            }
        } | ignore
    }
})

# Nix environment (env.nu is not auto-sourced in non-login sessions)
if ("NIX_PROFILES" not-in $env) and ($nu.env-path | path exists) {
    source ($nu.env-path)
}

# Shared environment with bash (last, so it wins over mise.nu and env.nu)
def --env import-bash-env [env_file: path] {
    let declared = (open --raw $env_file
        | lines
        | each {|line|
            let trimmed = ($line | str trim)
            if $trimmed =~ '^export\s+[A-Za-z_][A-Za-z0-9_]*=' {
                $trimmed | str replace --regex '^export\s+([A-Za-z_][A-Za-z0-9_]*)=.*$' '$1'
            } else {
                null
            }
        }
        | compact)

    let dump = (^bash -c 'for f in /etc/profile.d/*.sh; do [ -r "$f" ] && . "$f" >/dev/null 2>&1; done; [ -r "$1" ] && . "$1"; /usr/bin/env -0' _ $env_file | into string)

    for chunk in ($dump | split row (char nul)) {
        let pair = ($chunk | str replace --regex '^\n|\n$' '')
        if $pair =~ '^[A-Za-z_][A-Za-z0-9_]*=' {
            let key = ($pair | str replace --regex '^([A-Za-z_][A-Za-z0-9_]*)=.*$' '$1')
            let value = ($pair | str replace --regex '^[A-Za-z_][A-Za-z0-9_]*=' '')
            if ($key in $declared) or ($key not-in $env) {
                load-env {($key): (if $key == "PATH" { $value | split row (char esep) } else { $value })}
            }
        }
    }
}

let shared_env_file = ($env.HOME | path join ".config" "environment" "env.sh")
if ($shared_env_file | path exists) and ((which bash | is-not-empty)) {
    import-bash-env $shared_env_file
}

# Blood shims must win over anything imported below/above, including after
# mise's pre_prompt/PWD hooks rewrite PATH in interactive sessions.
if ($blood_shims | path exists) {
    $env.PATH = ($env.PATH | prepend $blood_shims | uniq)
    let blood_path_hook = {
        condition: {|| true }
        code: {|| $env.PATH = ($env.PATH | prepend ($env.HOME | path join ".blood" "shims") | uniq) }
    }
    $env.config.hooks.pre_prompt = (($env.config.hooks.pre_prompt | default []) | append $blood_path_hook)
    $env.config.hooks = ($env.config.hooks | upsert env_change.PWD (($env.config.hooks.env_change.PWD? | default []) | append $blood_path_hook))
}

# Image display helpers (Nushell TUI image widget; Kitty/Sixel/iTerm2/half-block).
def img [source: any] {
    tui image $source | tui run
}

def imgs [dir: path = "."] {
    let rows = (ls --all $dir
        | where type == file
        | where name =~ '(?i)\.(png|jpe?g|gif|webp|bmp|ico|tiff?)$'
        | sort-by name)
    if ($rows | is-empty) {
        print "No images found."
        return
    }
    $rows | tui split [(tui table) (tui preview --image-width "70%")] | tui run
}

# fzf shell integration (generated by `fzf --nushell`).
$env.FZF_DEFAULT_OPTS_FILE = ($env.HOME | path join ".config" "fzf" "config")
# Keep Atuin on Ctrl-R; fzf takes Ctrl-T (files), Alt-C (dirs), and **<Tab> completion.
$env.FZF_CTRL_R_COMMAND = ""
source ($nu.default-config-dir | path join "fzf.nu")
$env.config.completions.external.max_results = 100
