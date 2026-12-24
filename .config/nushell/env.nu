# Nushell environment — linked from dotfiles/.config/nushell/env.nu
# Loaded before config.nu.

# Local user binaries first, then interactive tools.
$env.PATH = ($env.PATH | prepend [
  ($env.HOME | path join ".cargo/bin")
  ($env.HOME | path join ".local/bin")
])

# Spicetify, when present.
let spicetify = ($env.HOME | path join ".spicetify")
if ($spicetify | path exists) {
  $env.PATH = ($env.PATH | append $spicetify)
}

# Android SDK: prefer the AUR system install, fall back to a home checkout.
let android_home = if ("/opt/android-sdk" | path exists) {
  "/opt/android-sdk"
} else if (($env.HOME | path join "android-sdk") | path exists) {
  $env.HOME | path join "android-sdk"
} else {
  null
}
if $android_home != null {
  $env.ANDROID_HOME = $android_home
  $env.ANDROID_SDK_ROOT = $android_home
  $env.PATH = ($env.PATH | append [
    ($android_home | path join "cmdline-tools/latest/bin")
    ($android_home | path join "platform-tools")
  ])
}

# zoxide (`z`, `zi`): generate the Nu module here, source it in config.nu.
# Keep the file present even without zoxide so sourcing it never fails.
let zoxide_file = ($env.HOME | path join ".zoxide.nu")
if (which zoxide | is-not-empty) {
  ^zoxide init nushell | save -f $zoxide_file
} else {
  "" | save -f $zoxide_file
}
