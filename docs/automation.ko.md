# 자동화와 에이전트 안전

[English](automation.md) | 한국어

이 문서는 `git-ident`가 관리하는 저장소에서 GitHub 또는 Git 명령을 실행하는
에이전트, 스크립트, CI 작업, 기타 자동화를 위한 문서입니다.

## GitHub CLI

일반 `gh` 명령은 주변 GitHub CLI 인증 상태를 사용합니다. 저장소가 `git-ident`로
관리되고 GitHub CLI 명령이 그 저장소에 선택된 프로필을 사용해야 한다면, 일반
`gh`가 안전하다고 가정하지 마세요. 선택된 프로필과 다른 GitHub 계정을 사용할 수
있습니다.

그럴 때는 다음 명령을 사용하세요.

```sh
git ident gh <args>
```

예:

```sh
git ident gh pr create
git ident gh issue create
```

저장소, 프로필, GitHub 인증이 준비되지 않아 `git ident gh <args>`가 실패하면
멈추고 실패를 보고하세요. 사용자가 명시적으로 요청하지 않았다면 일반 `gh`로
대체하지 말고, `gh auth login`을 실행하지 말고, GitHub credential이나
`git-ident` 프로필을 변경하지 말고, `GH_TOKEN`, `GITHUB_TOKEN`, 임시 credential
helper, 임시 Git config, `GIT_ASKPASS`로 우회하지 마세요.

`git-ident`가 관리하지 않는 저장소에서는 사용자가 GitHub CLI 작업을 명시적으로
요청했거나 의도한 GitHub 계정이 이미 분명할 때만 일반 `gh`를 사용하세요.

## Linked worktrees

프로필 파일은 사용자 설정이지만, 선택된 프로필은 저장소 경로별로 추적됩니다.
따라서 의도한 프로필이 이미 존재하더라도 linked worktree에서는 `profile: none`일
수 있습니다.

linked worktree에서 commit, push, pull request, issue, release 또는 다른 GitHub
작업을 하기 전에 다음 명령을 실행하세요.

```sh
git ident status
```

worktree에 선택된 프로필이 있으면 그 프로필을 사용하고 계속 진행합니다.

`profile: none`이 표시되면 source worktree 경로가 이미 명확할 때만 확인합니다.

```sh
git -C <source-worktree> ident status
```

다음 조건이 모두 참일 때만 linked worktree에 같은 기존 프로필을 적용합니다.

- source worktree 경로가 이미 명확함
- source worktree에 명확히 선택된 프로필이 있음
- linked worktree가 같은 저장소를 위한 것임
- 요청된 작업이 같은 GitHub 계정을 사용하려는 것이 명확함
- 프로필 적용이 저장소를 다른 identity로 바꾸지 않음

그 뒤 linked worktree를 다시 확인합니다.

```sh
git ident use <profile>
git ident status
```

의도한 프로필이나 GitHub 계정이 불명확하면 멈추고 사용자에게 확인하세요.

`profile: none`을 일반 `gh`, `GH_TOKEN`, `GITHUB_TOKEN`, `GIT_ASKPASS`, 임시
credential helper, 임시 Git config로 우회하지 마세요.

linked worktree 상태를 해결하는 과정에서 사용자가 명시적으로 요청하지 않았다면
`git-ident` 프로필 파일이나 GitHub credential을 생성, 편집, 삭제하거나 다른 방식으로
변경하지 마세요. 기존 프로필 선택을 `git ident use <profile>`로 적용하는 것은 위
조건을 만족할 때만 적절합니다.

## AGENTS.md 예시

이 저장소에서 에이전트가 작업한다면 `AGENTS.md` 또는 그에 해당하는 지침 파일의
기존 Git 관련 섹션에 다음 규칙을 추가하세요. 예를 들어 `## Git`, `## GitHub`,
`## Automation` 같은 섹션이 적절합니다. 해당 섹션이 없다면 `## Git` 섹션을 만들고
필요한 규칙을 추가하세요.

### GitHub CLI Rule

````md
### GitHub CLI

When a repository is managed by `git-ident` and a GitHub CLI command should use
that repository's selected profile, use `git ident gh <args>` instead of plain
`gh`.

Do not assume plain `gh` is safe in that situation. Plain `gh` uses the
ambient GitHub CLI authentication state and may use the wrong GitHub account.

If `git ident gh <args>` fails because the repository, profile, or
authentication is not ready, stop and report the failure. Do not fall back to
plain `gh`, do not run `gh auth login`, and do not change GitHub credentials or
`git-ident` profiles unless explicitly asked.

For repositories not managed by `git-ident`, use plain `gh` only when the user
explicitly requested the GitHub CLI action or the intended GitHub account is
already clear.
````

### Linked Worktrees Rule

````md
### Linked worktrees

Before commit, push, pull request, issue, release, or other GitHub work from a
linked worktree, run:

```sh
git ident status
```

If it reports `profile: none`, inspect the source worktree only when that path
is already known:

```sh
git -C <source-worktree> ident status
```

Apply the same existing profile only when the source worktree path is already
known, the source worktree has a clear selected profile, the linked worktree is
for the same repository, the requested work is intended to use the same GitHub
account, and applying the profile would not switch the repository to a
different identity:

```sh
git ident use <profile>
git ident status
```

Do not work around `profile: none` with `GIT_ASKPASS`, `GH_TOKEN`,
`GITHUB_TOKEN`, plain `gh`, ad hoc credential helpers, or temporary Git config.
If the intended profile or GitHub account is unclear, stop and ask.

Do not create, edit, remove, or otherwise change `git-ident` profile files or
GitHub credentials unless explicitly asked.
````
