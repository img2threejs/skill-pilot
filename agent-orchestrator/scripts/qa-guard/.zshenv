export PATH="$DISPATCH_QA_PATH"
if [[ -n ${DISPATCH_QA_CODEX_WRAPPER:-} ]]; then
  codex() { "$DISPATCH_QA_CODEX_WRAPPER" "$@"; }
fi
