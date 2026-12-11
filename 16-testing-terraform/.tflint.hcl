# tflint config. The "terraform" ruleset ships inside tflint, so no download is needed.
# Cloud-specific rules (for example the Google ruleset) are separate plugins:
# check the tflint docs for the plugin block and current version.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}
