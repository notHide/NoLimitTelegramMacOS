# Syncing Hidegram iOS changes to macOS

How to bring changes made in the Hidegram iOS fork into this app. Read it before moving the `submodules/telegram-ios` pin. To re-create an iOS screen or animation on macOS, read [PORTING_FROM_IOS.md](PORTING_FROM_IOS.md) instead.

## How the two repositories connect

| Piece | What it is |
|---|---|
| [notHide/Telegram-iOS](https://github.com/notHide/Telegram-iOS), branch `master` | The iOS app and the only place where shared code (TelegramCore, Postbox, ...) is changed. Usually checked out beside this repository as `../Telegram-iOS` |
| `submodules/telegram-ios` | That fork, pinned to one commit |
| `scripts/telegram-ios-macos.patch` | The official macOS changes to the shared code. It comes from upstream telegram-macos and is written for one official Telegram-iOS commit. Never edit it for a Hidegram change |
| `scripts/prepare-telegram-ios.sh` | Applies that patch to the submodule and checks out the MTProto engine revision macOS needs. `--reverse` removes the patch. Running it twice is safe |

Pushing to the iOS fork changes nothing here. A change reaches macOS only when the pin moves, and a pin move brings every commit between the old and the new pin.

`git status` always shows `m submodules/telegram-ios` once the patch is applied. That is expected: never commit the patched files inside the submodule.

## What a sync changes in the macOS app

| Changed in the iOS fork | Effect on macOS |
|---|---|
| `submodules/TelegramCore`, `Postbox`, `TelegramApi`, `MtProtoKit`, `SSignalKit` | Compiled into the app |
| Other modules named in a `Package.swift` or the Xcode project, such as `MediaPlayer`, `TelegramVoip`, `TelegramAudio`, `PasscodeCore`, `MetalEngine` | Compiled into the app |
| `submodules/TelegramUI` | None, except `Components/RichTextEditor` |
| `Telegram/` (iOS app target, extensions, app name) | None |

To check one module: `git grep -n "telegram-ios/submodules/<Module>" -- '*Package.swift' '*project.pbxproj'`. TelegramCore's own dependencies are in `submodules/telegram-ios/submodules/TelegramCore/Package.swift`.

A feature whose UI lives in iOS code needs its own macOS UI in `packages/`. The sync brings only its shared part.

## Procedure

Run everything from the root of this repository, in one shell session.

1. **Push the iOS change first.** The commit must be on `origin` of the iOS fork, or nobody else can fetch the pin.

2. **Check the starting state.** Apart from `m submodules/telegram-ios`, `git status --short` should be empty. Stop and ask about changes you did not make.

3. **Remove the macOS patch and fetch.** Only `third-party/mtproto-engine` may still be listed. Anything else is an edit made inside the submodule: find out whose it is before going on, because it belongs in the iOS fork.

   ```sh
   ios=submodules/telegram-ios
   sh scripts/prepare-telegram-ios.sh --reverse
   git -C "$ios" status --short
   git -C "$ios" fetch origin
   old=$(git -C "$ios" rev-parse HEAD)
   new=$(git -C "$ios" rev-parse origin/master)
   ```

4. **Review what comes in.** The last command lists removed public declarations. Search `Telegram-Mac` and `packages` for each one and update its callers in the same commit as the pin.

   ```sh
   git -C "$ios" log --oneline "$old..$new"
   git -C "$ios" diff --stat "$old" "$new" -- submodules third-party
   git -C "$ios" diff "$old" "$new" -- submodules | grep -E '^-.*(public|open) '
   ```

5. **Test the macOS patch on the new commit.** This uses a temporary index and leaves the files alone. If it reports an error, stop and go to [When the macOS patch does not apply](#when-the-macos-patch-does-not-apply).

   ```sh
   index=$(mktemp -u)
   GIT_INDEX_FILE="$index" git -C "$ios" read-tree "$new"
   GIT_INDEX_FILE="$index" git -C "$ios" apply --cached --check "$PWD/scripts/telegram-ios-macos.patch" && echo "patch applies"
   rm -f "$index"
   ```

6. **Move the pin and prepare again.** The submodule update must come before the prepare script, which then selects the MTProto engine revision for macOS.

   ```sh
   git -C "$ios" checkout --detach "$new"
   git -C "$ios" submodule update --init --recursive
   sh scripts/prepare-telegram-ios.sh
   git -C "$ios" apply --reverse --check "$PWD/scripts/telegram-ios-macos.patch" && echo "prepared"
   ```

7. **Build**, unless the user asked not to: `scripts/build-hidegram.sh`. If the build is skipped, say so in the commit message and to the user.

8. **Commit the pin** with any macOS code it needed. Stage explicit paths. Push only when the user asks.

   ```sh
   git add submodules/telegram-ios
   git diff --cached --submodule=log
   git commit
   ```

To give up after step 3, check out `$old` in the submodule and run `sh scripts/prepare-telegram-ios.sh`.

## Syncing only some commits

A pin cannot skip commits. Create a branch in the iOS fork from the current pin, cherry-pick the commits macOS needs, push it, and use that branch instead of `origin/master` in step 3.

For shared code that should behave differently per platform, use `#if os(macOS)` in the iOS fork instead of a branch.

## When the macOS patch does not apply

First find the cause. The official Telegram-iOS commit the patch was written for is the pin upstream telegram-macos uses:

```sh
git fetch upstream
git ls-tree upstream/master submodules/telegram-ios
```

- **The iOS fork merged a newer official release than that commit.** Wait for upstream telegram-macos to move its pin, or sync from a branch based on the older official commit, as in [Syncing only some commits](#syncing-only-some-commits).
- **A Hidegram change edits the same lines as the patch.** Rework that change in the iOS fork so that both apply, push it, and start again.

Do not apply the patch partially, use `--reject`, or edit it to make it fit.

## Merging upstream telegram-macos

An upstream merge can bring a new official pin together with a new `telegram-ios-macos.patch`. The two belong together:

1. Run `sh scripts/prepare-telegram-ios.sh --reverse` before merging, while the old patch file is still there.
2. Merge the new official Telegram-iOS commit into the iOS fork and push it.
3. In the macOS merge, take upstream's patch and prepare script, keep the `notHide/Telegram-iOS` URL in `.gitmodules`, and pin the fork's merge commit, never the official commit: that would drop every Hidegram change to the shared code.
4. Fetch the fork in the submodule, set `ios` and `old` as in step 3 and `new` to the fork's merge commit, and continue from step 4 of the procedure.

## Rules

- Change shared code in the iOS fork, never inside `submodules/telegram-ios`, and never as a second patch in `scripts/`.
- Never rewrite or force-push fork history that a macOS commit pins. The old commit could no longer be fetched.
- Use absolute URLs in the iOS fork's `.gitmodules`. A relative one resolves beside `notHide/Telegram-iOS`, where the repository does not exist, and breaks recursive clones.
- Always reverse the patch with the version of the file that was applied. If the file changed first, reverse the old one: `git show <commit>:scripts/telegram-ios-macos.patch | git -C submodules/telegram-ios apply --reverse`.
