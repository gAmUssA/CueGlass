---
# cueglass-83mm
title: Run Bundler and the App Store config checks in CI
status: todo
type: task
created_at: 2026-12-07T18:01:26Z
updated_at: 2026-12-07T18:01:26Z
---

CI runs neither bundle install nor scripts/test-app-store-config.sh, so a Gemfile.lock that cannot install passes (PR #22). Scope as its own CI pull request.
