# Releasing a StanJulia package: compat refresh, workflows, registration

**Work on one StanJulia package per session.** Don't switch to other StanJulia
projects (e.g. from StanSample into Stan or StanBase) from that session. When a
step involves another package, such as the release order below, do that
package's part in a separate session in its own folder. 

0. **Release order across StanJulia:** StanBase first, then the method packages
   (StanSample, StanOptimize, StanVariational, StanDiagnose, StanQuap,
   StanPathfinder), then Stan last. Widen a dependent's `[compat]` only after the
   version it points at is registered.
1. `git fetch && git status -sb`; pull with `--ff-only` (stash local edits first).
   After pulling, compare the stash with the new HEAD (`git stash show -p`):
   drop it if upstream already has those changes, otherwise reapply it
   (`git stash apply`) and resolve conflicts; drop it only once the result is right.
2. Do the compat refresh in a scratch environment (copy `Project.toml` there),
   or confirm `Manifest.toml` is git-ignored first:
   `Pkg.update()`, `Pkg.status(outdated=true, mode=PKGMODE_MANIFEST)`,
   `Pkg.why(...)` for blockers; widen `[compat]`. Also look for bounds that
   *narrow* (an old major/minor version dropped): that affects users on older
   versions, so mention it in the release notes. Look for Compathelper messages for this package and attempt to merge these if no problems are found.
   **Merging CompatHelper PRs** (StanIO#5, 8 December 2026):
   - First sort all open PRs into CompatHelper PRs and PRs from people
     (9 December 2026):
     ```
     gh pr list -R <org>/<repo> --json number,title,author,headRefName,baseRefName,reviewDecision,reviewRequests,isDraft \
       -q '.[] | "#\(.number) " + (if (.headRefName|startswith("compathelper/")) then "CompatHelper" else "PR by \(.author.login) -> \(.baseRefName), review: \(if .reviewDecision == "" then "no rule on base" else .reviewDecision end), requested: \([.reviewRequests[].login]|join(",")|if . == "" then "-" else . end)" end) + (if .isDraft then " [draft]" else "" end) + "  \(.title[0:60])"'
     ```
     - CompatHelper PRs: branch starts with `compathelper/`, author
       `app/github-actions`. Match on the branch, not the title. They also
       show `REVIEW_REQUIRED` under the 2-review rule, so `reviewDecision`
       alone doesn't separate them.
     - PRs from people: `reviewDecision` is `REVIEW_REQUIRED`,
       `CHANGES_REQUESTED` or `APPROVED`. It's empty when the base branch has
       no review rule (DiffEqBayesStan#27 targets a `release/...` branch, not
       `master`, so it's empty although 3 reviewers were requested): look at
       the base and the requested reviewers too. Don't use `--search
       "review:required"`: it misses PRs like that.
     - PRs from people are not part of the release workflow: report them to
       the user, never merge or close them.
   - Read each CompatHelper diff: `gh pr diff <n> -R <org>/<repo>`. CompatHelper may
     also reformat the file (StanIO#5 rewrote `StanIO = {path = ".."}` as a
     `[sources.StanIO]` table with `path = ".."`: same meaning, harmless).
   - Don't rely on the PR's checks. PRs CompatHelper opens with
     `GITHUB_TOKEN` (no deploy key) start no real workflows: GitHub creates
     CI/Documentation runs with **no jobs**, which show as failed ("This run
     likely failed because of a workflow file issue") once the branch is
     deleted. Ignore those; for a root `Project.toml` bump, test locally first
     (`gh pr checkout <n>`, then step 3), and always check the runs on the
     default branch after the merge.
   - The default branch requires **2 approving reviews**, so
     `gh pr merge <n> -R <org>/<repo> --squash --delete-branch` fails with
     "the base branch policy prohibits the merge". Merge with admin bypass,
     yourself (Claude Code's auto mode refuses `--admin` as overriding a
     review requirement):
     `gh pr merge <n> -R <org>/<repo> --squash --delete-branch --admin`,
     or tick "Merge without waiting for requirements to be met (bypass rules)"
     on the PR page.
   - Then `git pull --ff-only` and watch the CI and Documentation runs on the
     merge commit (`gh run list -R <org>/<repo> -L 4`, `gh run watch <id>
     --exit-status`). StanIO#5: both passed in ~1 min.
   - Merge them before the release commit (step 7) so the release includes
     them. A compat change in `docs/Project.toml` alone needs no release; one
     in the root `Project.toml` does.
3. Test on `julia +release` and on the lowest supported version (the `julia`
   lower bound in `[compat]`). A passing run isn't enough: look in the summary
   for testsets that show a `Total` but no `Pass` column, meaning they ran but
   checked nothing.
   A `Manifest.toml` written by a newer Julia breaks the older one
   (`Could not locate the source code for the Zstd_jll package`): test the
   lower bound in a copy of the package without `Manifest.toml`
   (`rsync -a --exclude Manifest.toml --exclude .git ./ /tmp/pkg110/`, then
   `julia +1.10 --project=/tmp/pkg110 -e 'using Pkg; Pkg.test()'`).
4. Check the workflows: action versions (Node 24), CI matrix includes `lts`,
   CompatHelper enabled (`gh workflow list --all`), TagBot has a working deploy
   key (`gh api repos/<org>/<repo>/keys`) and **no** `permissions:` block
   (TagBot manual: use the defaults; copy
   [example.yml](https://github.com/JuliaRegistries/TagBot/blob/master/example.yml)).
   Check the repo allows external actions:
   `gh api repos/<org>/<repo>/actions/permissions` must show
   `"allowed_actions":"all"`. If it says `local_only`, every run fails with
   `startup_failure`; fix with
   `gh api -X PUT repos/<org>/<repo>/actions/permissions -F enabled=true -f allowed_actions=all`,
   then start a new run (`gh workflow run CI.yml`), since startup failures
   can't be re-run.
   Look at recent CI history too (`gh run list -R <org>/<repo> -w CI.yml -L 5`):
   runs that fail in ~5 s with no test output usually mean a retired action.
   `actions/cache@v1`/`v2` are rejected outright ("uses a deprecated version
   of `actions/cache`"); StanIO's CI had failed that way on every push since
   v1.1.3 without anyone noticing.
   Check every workflow's `branches:` matches the default branch
   (`gh repo view <org>/<repo> --json defaultBranchRef -q .defaultBranchRef.name`):
   StanIO's `documentation.yml` triggered on `master` but the branch is `main`,
   so it had never run.
   **CompatHelper** (enabled isn't enough; check it actually runs):
   - `gh run list -R <org>/<repo> -w CompatHelper.yml -L 3`. If the workflow
     shows `disabled_inactivity` in `gh workflow list --all`, re-enable it
     (`gh workflow enable CompatHelper.yml -R <org>/<repo>`); GitHub disables
     scheduled workflows after 60 days without repository activity.
   - A failure after ~7 s with `julia: command not found` means the workflow
     predates the current template: the runner image no longer has Julia.
     Copy the two steps "Check if Julia is already available in the PATH" and
     "Install Julia, but only if it is not already available in the PATH"
     from the upstream template
     (`gh api repos/JuliaRegistries/CompatHelper.jl/contents/.github/workflows/CompatHelper.yml -q .content | base64 -d`),
     using `julia-actions/setup-julia@v3` (Node 24). StanIO fix: `47c6de5`.
   - After any change, run it by hand and watch it:
     `gh workflow run CompatHelper.yml -R <org>/<repo> --ref <default-branch>`,
     then `gh run watch <id> -R <org>/<repo> --exit-status`. In the log, the
     `which julia` step's `exit code 1` is expected (it decides to install
     Julia), and "The dependency was not found in any of the registries" for
     stdlibs (`Unicode`, `Serialization`, …) is harmless.
   - Then look for the PRs it opened (`gh pr list -R <org>/<repo>`; step 2).
     None opened means every bound already allows the newest version.
     CompatHelper only checks the root `Project.toml` unless the workflow
     passes `CompatHelper.main(; subdirs = ["", "docs"])`.
   **Documentation** (`gh run list -R <org>/<repo> -w documentation.yml -L 3`;
   no runs at all means it is broken). What fixed StanIO (commit `a46ca90`):
   - `documentation.yml`: `branches: [main]` (the default branch), tags,
     `pull_request`, `workflow_dispatch`; current actions (`checkout@v7`,
     `setup-julia@v3` with version `'1'`, `julia-actions/cache@v3`);
     `permissions: contents: write` (deploydocs pushes `gh-pages`),
     `actions: write`, `statuses: write`, `pull-requests: read`; only
     `GITHUB_TOKEN` in `env`, no deploy key needed for `dev` docs.
   - `docs/make.jl`: `deploydocs(repo = "github.com/<org>/<repo>.git",
     devbranch = "main", push_preview = true)`. Check the repo isn't an old
     personal one (StanIO's pointed at `goedman/StanIO.jl`).
   - `docs/Project.toml`: `Documenter = "1"` in `[compat]`.
     `Pkg.develop(PackageSpec(path=pwd()))` writes the package into `[deps]`
     plus a `[sources]` entry with your **absolute local path**: change it to
     `StanIO = {path = ".."}` before committing, or CI breaks.
   - Build locally first: `julia +release --project=docs/ -e 'using Pkg;
     Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'`, then
     `julia +release --project=docs/ docs/make.jl`. Documenter 1 fails on
     missing docstrings and broken `@ref`s; deployment is skipped locally.
     An `@autodocs` block with `Modules = [<Package>]` in `docs/src/index.md`
     lists all docstrings.
   - After the first successful run, check `git ls-remote --heads origin gh-pages`,
     then enable Pages (`gh api repos/<org>/<repo> -q .has_pages` is `false`
     until then):
     `gh api -X POST repos/<org>/<repo>/pages -f 'source[branch]=gh-pages' -f 'source[path]=/'`.
     Wait for `gh api repos/<org>/<repo>/pages -q .status` to say `built`,
     then check `https://<org>.github.io/<repo>/dev/` returns 200 (lowercase
     org: `stanjulia.github.io/StanIO.jl`). Takes under a minute.
   - Add badges to the README table, in a **Documentation** column:
     `[![][docs-stable-img]][docs-stable-url] [![][docs-dev-img]][docs-dev-url]`
     with
     `[docs-stable-img]: https://img.shields.io/badge/docs-stable-blue.svg`,
     `[docs-stable-url]: https://<org>.github.io/<repo>/stable`,
     `[docs-dev-img]: https://img.shields.io/badge/docs-dev-blue.svg` and
     `[docs-dev-url]: https://<org>.github.io/<repo>/dev`.
     Add the `stable` badge only once `stable/` exists on `gh-pages` (after
     the first tagged docs build, see the `stable` note below); until then
     its link is a 404. Check both links return 200 (`curl -sL -o /dev/null
     -w '%{http_code}\n' <url>`).
   - `stable` docs are built from release tags. Tags that TagBot pushes with
     `GITHUB_TOKEN` don't trigger other workflows, so they need TagBot's `ssh:`
     deploy key (`DOCUMENTER_KEY`), or a manual
     `gh workflow run documentation.yml -R <org>/<repo> --ref vX.Y.Z` (only
     works if that tag's `documentation.yml` has `workflow_dispatch`).
     Verified for StanIO v1.3.2: the TagBot tag started no Documentation run;
     the manual run on `--ref v1.3.2` passed in ~2 min and Documenter deployed
     `stable/`, `v1/`, `v1.3/` and `v1.3.2/` to `gh-pages`. Pages rebuilt
     within a minute (wait for
     `gh api repos/<org>/<repo>/pages/builds/latest -q .status` to say
     `built`), then `https://<org>.github.io/<repo>/stable/` returned 200.
     Without a deploy key, every release needs this manual run.
   A deploy key is only needed for tags to start the Documentation workflow
   themselves, or when a release commit changes a workflow file; with step 7
   followed, TagBot tags and releases with `GITHUB_TOKEN` alone (StanIO has
   no deploy key; v1.2.0 through v1.3.2 released fine).
5. Check testing is against latest CmdStan (currently 2.40.0):
   `gh release list -R stan-dev/cmdstan -L 1`. The version should be set in
   one place, `CMDSTAN_VERSION` in `CI.yml`, with the path derived from it
   (StanBase's pattern:
   `echo "CMDSTAN=/home/runner/cmdstan-${CMDSTAN_VERSION}/" >> "$GITHUB_ENV"`).
   If `CI.yml` hard-codes the version anywhere else (`grep -n "2\.[0-9][0-9]\.[0-9]" .github/workflows/CI.yml`),
   convert it to that pattern first.
   Skip this step for packages whose tests don't run CmdStan: StanIO only
   reads CmdStan output files from `data/`, so its CI installs no CmdStan.
6. Commit and push workflow changes **on their own**, watch CI.
7. Bump the version in `Project.toml` in a **separate release commit** that
   doesn't touch `.github/workflows/`. Push, watch CI.
   (If the release commit changes a workflow file, GitHub blocks TagBot from
   creating the release, and it has to be made by hand.)
   If the working copy has both kinds of change, commit them separately:
   `git add .github/workflows/` first, then `Project.toml`.
   A release with only a CI fix (no code or compat change) is a patch bump;
   it's optional, since users see no difference (StanIO 1.3.1 was one).
   Pushing directly to the default branch prints "Bypassed rule violations …
   Changes must be made through a pull request": expected with admin rights.
8. Check the release commit is pushed and is HEAD of the default branch
   (`master` or `main`; `git status -sb` shows no `ahead`), then comment
   `@JuliaRegistrator register` with `Release notes:` on that commit:
   `gh api repos/<org>/<repo>/commits/<full-sha>/comments -f body='…'`.
   JuliaRegistrator replies on the commit within a minute with the registry PR.
9. After the registry PR merges, check the TagBot run (~2 min later), then the
   tag and release: `gh release list -R <org>/<repo> -L 2`. Create the release
   by hand if TagBot couldn't:
   `gh release create vX.Y.Z -R <org>/<repo> --verify-tag --latest -F notes.md`.
   Typical timing (StanIO 1.3.1, a version-only release commit): registry PR
   merged ~16 min after it opened, TagBot started ~1½ min after the merge, and
   the tag and release (with the `Release notes:` text) appeared ~20 s later.
   To wait for the merge without polling by hand:
   `until [ "$(gh pr view <n> -R JuliaRegistries/General --json state -q .state)" != OPEN ]; do sleep 30; done`.
   Then check the Documentation workflow ran for the new tag and `stable/`
   exists (`gh api 'repos/<org>/<repo>/contents?ref=gh-pages' -q '.[].name'`);
   if not (expected without a deploy key), run
   `gh workflow run documentation.yml -R <org>/<repo> --ref vX.Y.Z`
   and see the `stable` note in step 4.
