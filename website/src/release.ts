// Keep the website on the native public-test release. GitHub's `latest` release
// still points to the older Electron channel and excludes prereleases.
export const release = {
  version: '1.15.14',
  build: '29',
  channel: 'Native Public Test',
  minimumSystem: 'macOS 15.0+',
  architecture: 'Universal · Apple Silicon + Intel',
  downloadUrl: 'https://github.com/Halewwang/Prism/releases/download/v1.15.14/Prism-1.15.14-universal-test.dmg',
  notesUrl: 'https://github.com/Halewwang/Prism/releases/tag/v1.15.14',
  checksumsUrl: 'https://github.com/Halewwang/Prism/releases/download/v1.15.14/SHA256SUMS.txt',
  homebrewCommand: 'brew install --cask --no-quarantine halewwang/tap/prism',
  homebrewTapUrl: 'https://github.com/Halewwang/homebrew-tap',
  repositoryUrl: 'https://github.com/Halewwang/Prism',
  issuesUrl: 'https://github.com/Halewwang/Prism/issues',
} as const;
