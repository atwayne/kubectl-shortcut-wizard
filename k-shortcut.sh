# ~/.config/zsh_functions/k-shortcut.sh
# kubectl shortcut wizard: namespace -> resource -> action via fzf

# Resource types shown in the type picker
_K_RESOURCE_TYPES=(
  pods deployments services ingresses secrets configmaps statefulsets
)

# Actions available for every resource type
_K_COMMON_ACTIONS=$'describe\nedit\ndelete'

# Extra actions prepended to common actions, keyed by resource type
typeset -A _K_EXTRA_ACTIONS
_K_EXTRA_ACTIONS=(
  [pods]=$'logs (stream)\nexec (bash)\nport-forward'
  [services]=$'port-forward'
  [deployments]=$'logs (all pods)\nrestart (rollout)\nport-forward'
  [statefulsets]=$'logs (all pods)\nrestart (rollout)\nport-forward'
  [secrets]=$'decode Opaque secret'
)

# Shared fzf wrapper with common layout options
_k_fzf() {
  local header=$1 height=$2 query=${3:-}
  fzf --height "$height" --layout=reverse --border \
      --header="$header" ${query:+--query="$query"}
}

# Pick namespace from arg or fzf; empty selection returns 1
_k_pick_namespace() {
  local ns=$1

  if [[ -n "$ns" ]]; then
    print -r -- "$ns"
    return 0
  fi

  local active_ns
  active_ns=$(kubectl config view --minify --output 'jsonpath={..namespace}' 2>/dev/null || echo "default")
  # Status message must go to stderr so ns=$(_k_pick_namespace) stays clean
  echo "Fetching namespaces..." >&2
  ns=$(kubectl get namespaces --no-headers | awk '{print $1}' | \
    _k_fzf "Select Namespace (Current context: $active_ns):" "40%" "$active_ns")

  [[ -n "$ns" ]] || return 1
  print -r -- "$ns"
}

# Pick a kubectl resource type within the namespace
_k_pick_resource_type() {
  local ns=$1 resource_type

  resource_type=$(print -l "${_K_RESOURCE_TYPES[@]}" | \
    _k_fzf "1. Select Resource Type in [$ns]:" "30%")

  [[ -n "$resource_type" ]] || return 1
  print -r -- "$resource_type"
}

# Pick a specific resource name from kubectl get output
_k_pick_resource_name() {
  local resource_type=$1 ns=$2 resource_name

  resource_name=$(kubectl get "$resource_type" -n "$ns" --no-headers 2>/dev/null | \
    _k_fzf "2. Select $resource_type:" "40%")

  [[ -n "$resource_name" ]] || return 1
  print -r -- "${resource_name%% *}"
}

# Build and pick an action for the selected resource
_k_pick_action() {
  local resource_type=$1 resource_name=$2 extra actions action

  extra=${_K_EXTRA_ACTIONS[$resource_type]}
  if [[ -n "$extra" ]]; then
    actions="${extra}"$'\n'"${_K_COMMON_ACTIONS}"
  else
    actions="$_K_COMMON_ACTIONS"
  fi

  action=$(print -r -- "$actions" | \
    _k_fzf "3. Action for $resource_type/$resource_name:" "30%")

  [[ -n "$action" ]] || return 1
  print -r -- "$action"
}

# kubectl describe wrapper
_k_action_describe() {
  kubectl describe "$1" "$2" -n "$3"
}

# kubectl edit wrapper
_k_action_edit() {
  kubectl edit "$1" "$2" -n "$3"
}

# kubectl delete wrapper
_k_action_delete() {
  kubectl delete "$1" "$2" -n "$3"
}

# Stream logs from a single pod
_k_action_logs_stream() {
  kubectl logs -f pod/"$2" -n "$3"
}

# Open an interactive bash shell in a pod
_k_action_exec_bash() {
  kubectl exec -it pod/"$2" -n "$3" -- /bin/bash
}

# Stream logs from all pods behind a controller
_k_action_logs_all_pods() {
  kubectl logs -f "$1"/"$2" -n "$3"
}

# Trigger a rollout restart on a controller
_k_action_restart() {
  kubectl rollout restart "$1"/"$2" -n "$3"
}

# Decode Opaque secret data keys via jq
_k_action_decode_secret() {
  local resource_name=$2 ns=$3 secret_type

  secret_type=$(kubectl get secret "$resource_name" -n "$ns" -o jsonpath='{.type}')
  if [[ "$secret_type" != "Opaque" ]]; then
    echo "Warning: Secret type is '$secret_type', not 'Opaque'. Attempting to decode anyway..."
  fi

  echo "--- Decoded Secret: $resource_name ---"
  if ! kubectl get secret "$resource_name" -n "$ns" -o json | \
    jq -r '.data | to_entries[] | "\(.key): \(.value | @base64d)"' 2>/dev/null; then
    echo "Error: Standard decoding failed. Ensure 'jq' is installed."
  fi
  echo "----------------------------------------"
}

# Port-forward with fzf port selection and optional local port override
_k_action_port_forward() {
  local resource_type=$1 resource_name=$2 ns=$3 jsonpath target_port local_port

  if [[ "$resource_type" = "services" ]]; then
    jsonpath='{.spec.ports[*].port}'
  else
    jsonpath='{..ports[*].containerPort}'
  fi

  target_port=$(kubectl get "$resource_type" "$resource_name" -n "$ns" -o jsonpath="$jsonpath" 2>/dev/null | \
    tr ' ' '\n' | sort -u | \
    _k_fzf "Select target port on $resource_name:" "20%")

  if [[ -z "$target_port" ]]; then
    echo "Port selection canceled."
    return 0
  fi

  echo -n "Enter local port [Press Enter to use $target_port]: "
  read -r local_port
  [[ -n "$local_port" ]] || local_port="$target_port"

  echo "Starting port-forward: localhost:$local_port -> $resource_type/$resource_name:$target_port"
  echo "Press Ctrl+C to stop forwarding."
  kubectl port-forward "$resource_type/$resource_name" "$local_port:$target_port" -n "$ns"
}

# Dispatch fzf action label to the matching handler
_k_run_action() {
  local action=$1 resource_type=$2 resource_name=$3 ns=$4

  case "$action" in
    describe)              _k_action_describe "$resource_type" "$resource_name" "$ns" ;;
    edit)                  _k_action_edit "$resource_type" "$resource_name" "$ns" ;;
    delete)                _k_action_delete "$resource_type" "$resource_name" "$ns" ;;
    "logs (stream)")       _k_action_logs_stream "$resource_type" "$resource_name" "$ns" ;;
    "exec (bash)")         _k_action_exec_bash "$resource_type" "$resource_name" "$ns" ;;
    "logs (all pods)")     _k_action_logs_all_pods "$resource_type" "$resource_name" "$ns" ;;
    "restart (rollout)")   _k_action_restart "$resource_type" "$resource_name" "$ns" ;;
    "decode Opaque secret") _k_action_decode_secret "$resource_type" "$resource_name" "$ns" ;;
    port-forward)          _k_action_port_forward "$resource_type" "$resource_name" "$ns" ;;
    *)                     echo "Unknown action." ;;
  esac
}

# Main entry: pick namespace, resource, action, then run kubectl
k() {
  local ns resource_type resource_name action

  ns=$(_k_pick_namespace "$1") || return 0
  resource_type=$(_k_pick_resource_type "$ns") || return 0
  resource_name=$(_k_pick_resource_name "$resource_type" "$ns") || return 0
  action=$(_k_pick_action "$resource_type" "$resource_name") || return 0
  _k_run_action "$action" "$resource_type" "$resource_name" "$ns"
}
