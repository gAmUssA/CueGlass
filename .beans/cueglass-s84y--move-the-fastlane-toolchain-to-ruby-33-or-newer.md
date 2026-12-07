---
# cueglass-s84y
title: Move the fastlane toolchain to Ruby 3.3 or newer
status: todo
type: task
created_at: 2026-12-07T18:01:26Z
updated_at: 2026-12-07T18:01:26Z
---

fastlane 2.242.0 warns that Ruby 3.2.2 support is ending. Dependabot resolves gems that need Ruby 3.3, so its lockfiles do not install on .ruby-version 3.2.2. Installing a Ruby needs the owner's yes.
