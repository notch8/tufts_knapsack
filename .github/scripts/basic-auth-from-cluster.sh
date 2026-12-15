#!/usr/bin/env bash
# Outputs the app's basic auth login (from its tufts-knapsack-env Secret) as step outputs user and password (masked).
set -euo pipefail
kubeconfig="$RUNNER_TEMP/kubeconfig"
trap 'rm -f "$kubeconfig"' EXIT
echo "$KUBECONFIG_FILE" | base64 -d > "$kubeconfig"
for key in user:HYKU_BASIC_AUTH_USER password:HYKU_BASIC_AUTH_PASSWORD; do
  value=$(kubectl --kubeconfig "$kubeconfig" -n "$NAMESPACE" get secret tufts-knapsack-env -o "jsonpath={.data.${key#*:}}" | base64 -d)
  [[ -n "$value" ]] || { echo "${key#*:} is empty in $NAMESPACE/tufts-knapsack-env"; exit 1; }
  [[ ${key%%:*} == password ]] && echo "::add-mask::$value"
  echo "${key%%:*}=$value" >> "$GITHUB_OUTPUT"
done
