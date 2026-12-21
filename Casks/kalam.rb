cask "kalam" do
  version :latest
  sha256 :no_check

  url "https://github.com/Parajulibkrm/kalam/releases/latest/download/Kalam.pkg"
  name "Kalam"
  desc "Multilingual romanized typing and voice dictation input method"
  homepage "https://github.com/Parajulibkrm/kalam"

  pkg "Kalam.pkg"

  uninstall quit:    "io.veez.inputmethod.Kalam",
            pkgutil: "io.veez.inputmethod.Kalam",
            delete:  [
              "/Library/Input Methods/Kalam.app",
              "/Applications/Kalam.app",
            ]

  zap trash: [
    "~/Library/Input Methods/Kalam.app",
    "~/Applications/Kalam.app",
  ]

  caveats <<~EOS
    After installation, add the keyboard:
      System Settings → Keyboard → Input Sources → + → English → Kalam (or your language)

    If it doesn't appear, log out and log back in.

    Dictation: hold Right Option and speak. Allow the microphone when asked.
  EOS
end
