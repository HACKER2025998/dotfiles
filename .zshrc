# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:/usr/local/bin:$PATH

export ZSH="$HOME/.oh-my-zsh"

# Prompt: Starship (~/.config/starship.toml). The old theme was agnosterzak;
# to go back, set ZSH_THEME="agnosterzak" and remove the starship line at the end.
ZSH_THEME=""

plugins=(
    git
    archlinux
    zsh-autosuggestions
    zsh-syntax-highlighting
)

source $ZSH/oh-my-zsh.sh

# Check archlinux plugin commands here
# https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/archlinux

# Display Pokemon-colorscripts
# Project page: https://gitlab.com/phoneybadger/pokemon-colorscripts#on-other-distros-and-macos
#pokemon-colorscripts --no-title -s -r #without fastfetch
#pokemon-colorscripts --no-title -s -r | fastfetch -c $HOME/.config/fastfetch/config-pokemon.jsonc --logo-type file-raw --logo-height 10 --logo-width 5 --logo -
# Full fastfetch (~/.config/fastfetch/config.jsonc) when a terminal opens
fastfetch

# fastfetch. Will be disabled if above colorscript was chosen to install
#fastfetch -c $HOME/.config/fastfetch/config-compact.jsonc

# Set-up icons for files/directories in terminal using lsd
alias ls='lsd'
alias l='ls -l'
alias la='ls -a'
alias lla='ls -la'
alias lt='ls --tree'

# Set-up FZF key bindings (CTRL R for fuzzy history finder)
source <(fzf --zsh)

HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt appendhistory

export NVM_DIR="$HOME/.nvm"
# nvm en chargement paresseux (gagne ~0.4s au demarrage) :
# node/npm du dernier node installe sont dans le PATH tout de suite,
# nvm.sh n'est charge qu'au premier appel de "nvm".
_nvm_node=( "$NVM_DIR"/versions/node/*(N/On[1]) )
[ -n "$_nvm_node" ] && export PATH="$_nvm_node/bin:$PATH"
unset _nvm_node
nvm() {
  unset -f nvm
  [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
  [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
  nvm "$@"
}
export PATH="$HOME/flutter/bin:$PATH"

export PATH="$PATH:$ANDROID_HOME/cmdline-tools/latest/bin"

export ANDROID_HOME=$HOME/Android/Sdk
export ANDROID_SDK_ROOT=$HOME/Android/Sdk
export PATH="$PATH:$ANDROID_HOME/platform-tools"
export PATH="$PATH:$HOME/.dotnet/tools"

export PATH="$HOME/.local/bin:$PATH"


# Added by Antigravity CLI installer
export PATH="$HOME/.local/bin:$PATH"

# alais pour tp dhcp server on linux
alias tp-on='sudo nmcli connection up "Bridge-TP" && sudo ip link set enp2s0 promisc on && echo "Mode TP Bridge activé (enp2s0 sans IP)"'
alias tp-off='sudo nmcli connection down "Bridge-TP" && sudo ip link set enp2s0 promisc off && echo "Mode Bureau normal rétabli"'
# alias pour tlp standart et long life
alias longlife-bat='sudo tlp setcharge 0 1 BAT0'
alias standart-bat='sudo tlp setcharge 0 0 BAT0'

. "$HOME/.atuin/bin/env"

eval "$(atuin init zsh)"

# Starship prompt (keep this last)
eval "$(starship init zsh)"
