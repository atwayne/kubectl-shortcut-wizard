# k-shortcut.sh

Interactive kubectl shortcut for zsh.

It adds a function named `k` that guides you through:
1. Namespace
2. Resource type
3. Resource name
4. Action

Selections use `fzf`, then run the matching `kubectl` command.

## Requirements

- `kubectl`
- `fzf`
- `jq` (only needed for secret decode action)

## Install

Source the script from your zsh config:

```zsh
source ~/.config/zsh_functions/k-shortcut.sh
```

Reload shell:

```zsh
exec zsh
```

## Usage

Open interactive picker (namespace first):

```zsh
k
```

Start in a specific namespace:

```zsh
k my-namespace
```

## Examples

View pod logs:
1. Run `k`
2. Pick namespace
3. Pick `pods`
4. Pick pod
5. Pick `logs (stream)`

Restart a deployment:
1. Run `k team-a`
2. Pick `deployments`
3. Pick deployment
4. Pick `restart (rollout)`

Port-forward a service:
1. Run `k`
2. Pick namespace
3. Pick `services`
4. Pick service
5. Pick `port-forward`
6. Pick target port, then enter local port (or press Enter to reuse target)

Decode an Opaque secret:
1. Run `k`
2. Pick namespace
3. Pick `secrets`
4. Pick secret
5. Pick `decode Opaque secret`

## Notes

- Cancel at any picker to exit without running a command.
- `exec (bash)` expects `/bin/bash` in the container.
- `logs (all pods)` and `restart (rollout)` are for controllers like deployments/statefulsets.