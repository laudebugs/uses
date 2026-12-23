# Uses

## Setup Process for new device
To set up a new device:

### Linux 🐧 (90% there)
```bash
apt install curl
curl https://raw.githubusercontent.com/laudebugs/uses/master/linux/setup.sh | bash
```

### MacOS 🖥 (Work in Progress)
```bash
curl https://raw.githubusercontent.com/laudebugs/uses/master/macos/setup.sh | bash
```


## API keys from the keychain: `withkey`

[`withkey`](dotfiles/zsh/withkey.zsh) gives one command the API keys it needs, read from the macOS login keychain, so no key sits in `~/.zshrc` or in every shell's environment.

```sh
withkey RESEND_API_KEY -- resend whoami   # the keys you name
withkey -- resend whoami                  # tick keys in a menu, then run the command
withkey                                   # tick keys, then open a shell with them
```

In the menu, the arrow keys move, Space ticks or unticks a key, and Enter runs the command. It uses [gum](https://github.com/charmbracelet/gum) when installed, and its own menu otherwise.

### Install

```sh
mkdir -p ~/.config/zsh
curl -fsSL https://raw.githubusercontent.com/laudebugs/uses/master/dotfiles/zsh/withkey.zsh -o ~/.config/zsh/withkey.zsh
brew install gum   # optional: a nicer menu
```

Then add this line to `~/.zshrc` and open a new terminal:

```sh
[[ -r ~/.config/zsh/withkey.zsh ]] && source ~/.config/zsh/withkey.zsh
```

### Store a key

Each key is a generic password in the login keychain, with your user name as the account and the variable's name as the service.

```sh
withkey-add RESEND_API_KEY
```

It asks for the value and a confirmation without showing either, and only replaces an existing key once confirmed. The key is stored in the login keychain with no trusted apps, so each time `withkey` reads it, macOS asks for your login password. Click **Allow**, not **Always Allow**, or macOS stops asking.

### Lock it down

Make root own the script and its folder, so changing either needs your password:

```sh
sudo chown root:wheel ~/.config/zsh ~/.config/zsh/withkey.zsh
sudo chmod 755 ~/.config/zsh
sudo chmod 644 ~/.config/zsh/withkey.zsh
```

Edit it later with `sudoedit ~/.config/zsh/withkey.zsh`. To stop another program from redefining `withkey`, lock `~/.zshrc` the same way; installers that append to it will then fail, and you add their lines with `sudoedit`.

## Editors

### VS Code

VS Code ofc, but slowly picking up Vim

### Vim

Adopting vim. Obtained original [.vimrc](dotfiles/.vimrc) from @Seankwon.

## Fonts

I use either the following fonts interchangeably

- [Cascadia Code](https://github.com/microsoft/cascadia-code)
- [IBM plex](https://github.com/IBM/plex)
- [Fira Code](https://github.com/tonsky/FiraCode)
- [Operator Mono](https://github.com/lbugasu/laudebugs/tree/master/fonts/Operator%20Mono)
- [Source Code Pro](https://adobe-fonts.github.io/source-code-pro/)

For fonts with Ligatures, I found some useful versions of some fonts found above at [Nerd Fonts](https://www.nerdfonts.com/font-downloads)



