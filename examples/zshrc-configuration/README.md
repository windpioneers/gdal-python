# Example zsh configuration

An optional [`.zshrc`](.zshrc) for the `-dev` images, which sets up oh-my-zsh with the
[spaceship](https://github.com/spaceship-prompt/spaceship-prompt) prompt (already installed in the image) and a
handful of plugins (git, history, python).

To use it in a devcontainer based on the [example](../devcontainer), copy it into your repository's `.devcontainer`
folder and add this to `.devcontainer/Dockerfile`:

```dockerfile
COPY --chown=vscode:vscode .devcontainer/.zshrc /home/vscode/.zshrc
```

This replaces the image's default `~/.zshrc`. direnv keeps working, because its hook is in the system-wide `/etc/zsh/zshrc`.
