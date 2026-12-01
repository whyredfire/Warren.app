export const repositoryURL = "https://github.com/whyredfire/Warren.app";
export const releasesURL = `${repositoryURL}/releases`;

/** Every release names its archive Warren.zip, so this link always gets the latest. */
export const downloadURL = `${releasesURL}/latest/download/Warren.zip`;

export const quarantineCommand =
  "xattr -dr com.apple.quarantine /Applications/Warren.app";

export const brewCommands = [
  "brew tap whyredfire/warren https://github.com/whyredfire/Warren.app",
  "brew install --cask whyredfire/warren/warren",
];
