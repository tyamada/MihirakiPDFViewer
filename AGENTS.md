# Repository Instructions

## Build Number Updates

Whenever `CURRENT_PROJECT_VERSION` or another build-number source is updated, treat the change as a release-documentation update as well.

Before completing the change:

1. Review the in-app Help screen and update its content to match the current UI, settings, diagnostics, and supported features.
2. Review `LICENSE` and update any version-dependent, year-dependent, attribution, or distribution information when needed.
3. Review and update both `README.md` and `README_ja.md` so their feature descriptions, screenshots, requirements, and usage instructions match the current app.
4. Review every `docs/*.html` file and update all applicable localized pages to match the current app specification. Keep equivalent content synchronized across languages.
5. Verify that no obsolete feature names, screen descriptions, version/build references, or unsupported behavior remain in these files.

Do not consider a build-number update complete until these reviews have been performed. Files that require no textual change may remain untouched, but they must still be checked.

## App Publication Updates

Whenever a new version of the app is published on the App Store or its distribution countries/regions are updated, update both the repository READMEs and the GitHub Pages site (`docs/`) to reflect the live release state.

Before completing the publication follow-up:

1. Update both `README.md` and `README_ja.md` (status banner, version history, supported languages, and live distribution countries/regions) to match the published App Store state.
2. Update every localized `docs/*.html` page (`index*.html`, `support*.html`, `privacy*.html`) so the published version, distribution countries/regions, language switcher, and feature descriptions are synchronized across all supported languages.
3. Run `python3 scripts/check_docs.py` (and `python3 -m unittest discover -s scripts -p 'test_check_docs.py'`) to verify HTML structure and local references, then commit and push to `main` so GitHub Pages publishes the updates.
4. Verify that the live GitHub Pages URLs (`https://tyamada.github.io/MihirakiPDFViewer/...`) return `HTTP 200` and reflect the updated version and region count.

## Pre-Push Local CI Verification

Before pushing any commit to a remote branch (`git push`), run the applicable GitHub Actions CI checks locally and confirm that all of them pass without errors.

1. For changes touching `docs/**`, `README*.md`, or documentation/sample scripts:
   - `python3 scripts/check_docs.py`
   - `python3 -m unittest discover -s scripts -p 'test_check_docs.py'`
   - `python3 scripts/check_sample_hub_links.py`
   - `python3 -m unittest discover -s scripts -p 'test_prepare_sample_fixtures.py'`
2. For changes touching iOS source files, tests, `*.xcstrings`, `MihirakiPDFViewer.xcodeproj/**`, `Products.storekit/**`, or regression fixtures:
   - `python3 scripts/check_regression_fixtures.py`
   - Run the full unit test suite matching `.github/workflows/ios.yml`:
     `xcodebuild test -project MihirakiPDFViewer.xcodeproj -scheme CI -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -parallel-testing-enabled NO -only-testing:MihirakiPDFViewerTests CODE_SIGNING_ALLOWED=NO` (using `python3 scripts/ci_simulator.py` to select a compatible simulator).
3. Do not push until all applicable local CI checks pass with zero errors. If any check fails, fix the cause and re-run locally before pushing.
