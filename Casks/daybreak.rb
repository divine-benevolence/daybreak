# Homebrew cask for Daybreak. This repository doubles as its tap:
#   brew install --cask divine-benevolence/daybreak/daybreak
# The release workflow updates version and sha256 when a new tag is published.
cask "daybreak" do
  version "0.1.0"
  sha256 "6cdee6f5a17adfeb0f89f0ba147cb42119eee72be115e3c8cc9edae9d9408c9c"

  url "https://github.com/divine-benevolence/daybreak/releases/download/v#{version}/Daybreak-#{version}.zip"
  name "Daybreak"
  desc "Claude usage in the menu bar, with a ping when the limit resets"
  homepage "https://github.com/divine-benevolence/daybreak"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "Daybreak.app"

  uninstall quit: "io.github.divine-benevolence.daybreak"

  zap trash: [
    "~/Library/Application Support/Daybreak",
    "~/Library/Preferences/io.github.divine-benevolence.daybreak.plist",
  ]
end
