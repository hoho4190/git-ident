# git-ident 명령 상세 문서

[English](commands.md) | 한국어

이 문서는 `git ident` 명령을 자세히 설명합니다. 빠른 시작과 설치 흐름은
메인 [README](../README.ko.md)를 참고하세요.

## 목차

- [사용법 요약](#사용법-요약)
- [최상위 사용법](#최상위-사용법)
- [프로필 관련 명령](#프로필-관련-명령)
  - [`list`, `ls`](#list-ls)
  - [`add`](#add)
  - [`show`](#show)
  - [`edit`](#edit)
  - [`remove`, `rm`](#remove-rm)
- [저장소 관련 명령](#저장소-관련-명령)
  - [`use`](#use)
  - [`current`](#current)
  - [`status`](#status)
  - [`gh`](#gh)
  - [`unset`](#unset)
  - [`check`](#check)
  - [`reapply`](#reapply)

## 사용법 요약

아래 명령 설명은 프로필을 먼저 관리하고, 그 다음 저장소에 적용하고
점검하는 흐름으로 정렬되어 있습니다.

```text
git ident list
git ident ls
git ident add <profile>
git ident show [--json] <profile>
git ident edit <profile>
git ident remove [--force] <profile>
git ident rm [--force] <profile>
git ident use <profile>
git ident current
git ident status [--json]
git ident gh <gh-args>
git ident unset
git ident check
git ident reapply [--prune]
```

## 최상위 사용법

최상위 옵션:

```sh
git ident --version
# or
git ident -V
```

두 명령은 현재 버전을 출력합니다.

```text
git-ident 1.0.0
```

짧은 내장 최상위 도움말을 보려면 `git-ident --help`를 실행하세요.
`git ident --help`처럼 Git을 통해 실행하면 설치된 매뉴얼 페이지로 연결될 수
있습니다.

`gh`를 제외한 명령은 명령별 도움말을 위한 `-h`와 `--help`를 지원합니다. `-`로
시작하는 인자는 옵션으로 처리되며, 지원하지 않는 옵션은 명령을 실행하기 전에
오류와 함께 종료합니다. `git ident gh <args>`는 인자를 GitHub CLI로 전달합니다.

`git ident`를 명령 없이 실행하면 usage와 help hint를 출력하고 상태 코드 1로
종료합니다.

```text
usage: git ident <command> [profile]
hint: run git ident --help
```

## 프로필 관련 명령

### `list`, `ls`

설정된 프로필 이름을 나열합니다.

```sh
git ident list
# or
git ident ls
```

명령은 프로필 이름을 한 줄에 하나씩 출력합니다. 설정된 프로필이 없으면
아무것도 출력하지 않고 성공 종료합니다.

### `add`

프로필을 생성합니다.

```sh
git ident add alice
```

명령은 이름, 이메일 주소, 서명 키 지문, GitHub 인증 사용자를 프롬프트로
입력받고 다음 경로에 프로필을 씁니다.

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/profiles/alice.json
```

`signingKey` 필드는 키 자체가 아니라 SSH 공개 키 지문을 저장합니다. 값은 OpenSSH
도구가 출력하는 `SHA256:<fingerprint>` 형식이어야 합니다.
`~/.ssh/id_ed25519.pub` 같은 경로, 원문 공개 키, `MD5:` 지문은
거부됩니다.

`git-ident`는 지문만 검증하고 저장합니다. 서명 커밋 또는 태그를 만들려면 해당
키와 짝이 되는 개인 키를 SSH agent에서 사용할 수 있어야 합니다.

GitHub 인증 사용자는 필수입니다. Provider `gh`, host `github.com`과 함께 프로필
인증 메타데이터로 저장되며, `git-ident`가 HTTPS Git 인증 토큰을 `gh`에서 요청할
때 사용하는 GitHub 사용자 이름입니다.

프로필 이름은 `-`로 시작할 수 없고, `.` 또는 `..`일 수 없으며, 공백이나
`/`를 포함할 수 없습니다.

### `show`

프로필 상세 정보를 보여줍니다.

```sh
git ident show alice
```

명령은 프로필 필드를 `key: value` 줄로 출력합니다.

```text
profile: alice
name: Alice Kim
email: alice@example.com
signingKey: SHA256:1111111111111111111111111111111111111111111
authProvider: gh
authHost: github.com
authUser: alice
```

간결한 JSON을 출력하려면 `--json`을 사용합니다.

```sh
git ident show --json alice
# or
git ident show alice --json
```

```json
{"profile":"alice","name":"Alice Kim","email":"alice@example.com","signingKey":"SHA256:1111111111111111111111111111111111111111111","auth":{"provider":"gh","host":"github.com","user":"alice"}}
```

존재하지 않는 프로필을 show하면 오류로 종료합니다.

### `edit`

프로필을 수정합니다.

```sh
git ident edit alice
```

명령은 이름, 이메일 주소, 서명 키 지문, GitHub 인증 사용자를 프롬프트로
입력받습니다. 각 필드에는 현재 값이 표시되고, Enter를 누르면 현재
값을 유지합니다.

```text
name [Alice Kim]:
email [alice@example.com]:
signing key fingerprint [SHA256:1111111111111111111111111111111111111111111]:
GitHub auth user [alice]:
```

`signingKey` 지문과 GitHub 인증 사용자는 `git ident add`와 같은 방식으로
검증됩니다. 존재하지 않는 프로필을 수정하면 오류로 종료합니다.

프로필 파일을 업데이트한 뒤, `projects.json`에서 해당 프로필을 사용하는 모든
추적된 저장소에 프로필을 다시 적용합니다. 다시 적용하는 중 하나라도 실패하면
이전 프로필 파일을 복구하고 오류로 종료합니다. 업데이트된 저장소는 다음처럼
출력됩니다.

```text
updated profile file: alice
reapplying profile to tracked repositories: alice
applied profile: /path/to/repository
updated profile: alice
```

추적된 경로가 사라졌거나 Git 저장소가 아니거나 기록된 저장소 루트와 다르게
해석되면 경고를 출력하고 `projects.json` 항목은 유지합니다.

```text
warning: repository /old/path/repository: missing
warning: repository /path/to/not-repository: not a git repository
warning: repository /path/to/repository/subdir: repository root mismatch
```

### `remove`, `rm`

프로필을 제거합니다.

```sh
git ident remove alice
# or
git ident rm alice
```

두 명령은 다음 프로필 파일을 삭제합니다.

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/profiles/alice.json
```

추적된 저장소가 아직 해당 프로필을 사용 중이면 명령은 오류로 종료하고 프로필
파일은 그대로 둡니다.

```text
error: profile is used by tracked repositories: alice
  /path/to/repository
hint: use --force to remove the profile file anyway
```

그래도 프로필 파일만 제거하려면 `--force`를 사용합니다.

```sh
git ident remove --force alice
```

강제 제거는 어떤 저장소의 로컬 Git 설정도 복구하지 않고, `projects.json` 항목도
제거하지 않습니다. 이후 `git ident check`, `git ident status`,
`git ident reapply`가 해당 추적된 저장소에 대해 없는 프로필 오류를 보고할 수
있습니다.

존재하지 않는 프로필을 제거하면 오류로 종료합니다.

## 저장소 관련 명령

### `use`

현재 Git 저장소에 프로필을 적용합니다.

```sh
git ident use alice
```

명령은 저장소 안의 어떤 하위 디렉터리에서도 실행할 수 있습니다. 선택된 프로필은
저장소 루트 경로 기준으로 다음 파일에 저장됩니다.

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/projects.json
```

현재 저장소의 로컬 Git 커밋 메타데이터도 설정합니다.

```sh
git config --local user.name "<profile name>"
git config --local user.email "<profile email>"
git config --local user.useConfigOnly true
```

커밋과 태그의 SSH 서명도 설정합니다.

```sh
git config --local gpg.format ssh
git config --local user.signingKey "key::<SSH public key from agent>"
git config --local commit.gpgSign true
git config --local tag.gpgSign true
```

`git ident use`는 현재 SSH agent에서 프로필 지문과 일치하는 공개 키를 찾습니다.
일치하는 공개 키를 사용할 수 없으면 저장소에 프로필을
적용하기 전에 실패합니다.

`origin.url` 또는 `origin.pushurl` 중 하나가 HTTPS GitHub URL이면, 프로필의
GitHub 인증 사용자가 이미 `gh`로 인증되어 있는지 확인합니다.

```sh
gh auth token --hostname github.com --user "<GitHub auth user>"
```

그 뒤 저장소 로컬 HTTPS credential을 설정합니다.

```sh
git config --local credential.https://github.com.username "<GitHub auth user>"
git config --local --add credential.https://github.com.helper ""
git config --local --add credential.https://github.com.helper "!git-ident credential-helper"
```

빈 helper 항목은 이 credential context에서 더 낮은 우선순위의 helper를
reset하므로, 해당 저장소는 Git HTTPS 작업에 프로필이 선택한 GitHub 계정을
사용합니다. `gh pr create` 같은 일반 `gh` 명령은 이 Git credential 설정의
영향을 받지 않습니다. 현재 저장소에 선택된 프로필로 GitHub CLI를 실행하려면
`git ident gh <args>`를 사용합니다.

설정된 모든 `origin.url`과 `origin.pushurl`이 SSH 원격 URL이면 원격 인증을
설정하지 않고 다음 안내를 출력합니다.

```text
note: SSH remote authentication is handled by your SSH setup
```

`git ident use`가 저장소를 처음 관리할 때는 이전 로컬 값을 `projects.json`에
백업합니다. 그래야 `git ident unset`이 복구할 수 있습니다. Credential helper는
multi-value 설정으로 백업되고 원래 순서로 복구됩니다.

존재하지 않는 프로필을 사용하면 오류로 종료합니다. GitHub 인증 사용자가 없는
프로필을 사용해도 오류로 종료합니다.

### `current`

현재 Git 저장소에 선택된 프로필을 보여줍니다.

```sh
git ident current
```

명령은 프로필 이름만 출력합니다. 현재 저장소에 선택된 프로필이 없으면
아무것도 출력하지 않고 성공 종료합니다.

### `status`

현재 Git 저장소에 선택된 프로필 상세 정보를 보여줍니다.

```sh
git ident status
```

명령은 저장소 루트, `origin` 원격 URL 정보, 선택된 프로필 필드를
출력합니다.

```text
repository: /path/to/repository
remoteUrl: https://github.com/owner/repo.git
remotePushUrl: https://github.com/owner/repo-push.git
profile: alice
name: Alice Kim
email: alice@example.com
signingKey: SHA256:1111111111111111111111111111111111111111111
authProvider: gh
authHost: github.com
authUser: alice
```

간결한 JSON을 출력하려면 `--json`을 사용합니다.

```sh
git ident status --json
```

```json
{"repository":"/path/to/repository","remote":{"url":"https://github.com/owner/repo.git","pushUrls":["https://github.com/owner/repo-push.git"]},"profile":"alice","name":"Alice Kim","email":"alice@example.com","signingKey":"SHA256:1111111111111111111111111111111111111111111","auth":{"provider":"gh","host":"github.com","user":"alice"}}
```

현재 저장소에 선택된 프로필이 없으면 성공 종료하고 원격 상세 정보는 계속
출력합니다.

```text
repository: /path/to/repository
remoteUrl: none
profile: none
```

`--json`에서는 같은 상태가 다음처럼 출력됩니다.

```json
{"repository":"/path/to/repository","remote":{"url":null,"pushUrls":[]},"profile":null}
```

### `gh`

현재 저장소에 선택된 프로필로 GitHub CLI를 실행합니다.

```sh
git ident gh pr list
```

명령은 관리되는 저장소 안의 어떤 하위 디렉터리에서도 실행할 수 있습니다.
`projects.json`에서 저장소에 선택된 프로필을 읽고, 프로필의 GitHub 인증
메타데이터를 검증한 뒤 다음 명령으로 선택된 사용자의 토큰을 가져옵니다.

```sh
gh auth token --hostname github.com --user "<GitHub auth user>"
```

그 뒤 한 번의 하위 `gh` 명령에만 해당 토큰을 `GH_TOKEN`으로 전달합니다. 토큰은
셸에 export하지 않습니다. 주변 환경의 `GH_TOKEN`, `GITHUB_TOKEN`,
`GH_ENTERPRISE_TOKEN`, `GITHUB_ENTERPRISE_TOKEN`은 토큰 조회 전과 하위 명령 실행
전에 unset되므로 저장소 프로필을 덮어쓰지 않습니다.

저장소 프로필과 토큰을 확인한 뒤, `git ident gh --help`는 GitHub CLI에
`gh --help`로 전달됩니다. `git-ident` 명령 도움말을 출력하지 않습니다.

현재 경로가 Git 저장소 안이 아니거나, 저장소에 선택된 `git-ident` 프로필이
없거나, 프로필 파일이 없거나 GitHub 인증 메타데이터가 잘못되었거나, 선택된 GitHub
사용자가 `gh`로 인증되어 있지 않으면 요청한 `gh` 명령을 실행하지 않고 실패합니다.
일반 `gh`로 대체 실행하지 않습니다.

### `unset`

현재 Git 저장소에 선택된 프로필을 해제합니다.

```sh
git ident unset
```

명령은 `git ident use`가 백업해 둔 로컬 Git 커밋 메타데이터, 서명 설정, HTTPS
credential 설정을 복구한 뒤 현재 저장소의 프로필 선택을 다음 파일에서 제거합니다.

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/projects.json
```

프로필 파일은 제거하지 않습니다. 현재 저장소에 선택된 프로필이 없으면 성공
종료하고 로컬 Git 설정은 변경하지 않습니다.

```text
no profile configured for this repository
```

### `check`

`projects.json`과 설정된 프로필 파일을 변경 없이 검사합니다.

```sh
git ident check
```

명령은 프로필 파일 구조, 서명 키 지문, GitHub 인증 메타데이터, 추적된 저장소
경로, 저장소 프로필 참조, 복구 작업에 필요한 최소 백업 메타데이터 구조를
검증합니다. Git 저장소 밖에서도 실행할 수 있습니다.

`check`가 유용한 시점:

- 프로필 JSON 파일을 직접 편집한 뒤
- `git ident`가 관리하던 저장소를 이동하거나 삭제한 뒤
- 제거 전에 어떤 저장소가 백업에서 복구될지 확인하고 싶을 때

유효한 프로필은 다음처럼 출력됩니다.

```text
profile: alice (ok)
```

없는 추적 저장소, 더 이상 Git 저장소가 아닌 경로, 저장소 루트 불일치는 경고로
보고됩니다.

```text
warning: repository /old/path/repository: missing
warning: repository /path/to/not-repository: not a git repository
warning: repository /path/to/repository/subdir: repository root mismatch
```

경고는 명령을 실패시키지 않습니다. 잘못된 JSON, 잘못된 프로필 파일, 지원하지 않는
`projects.json` 버전, 잘못된 저장소 항목, 없는 프로필이나 잘못 참조된 프로필은
오류로 보고되고 0이 아닌 상태 코드로 종료합니다.

### `reapply`

`projects.json`에 추적된 저장소에 프로필을 다시 적용합니다.

```sh
git ident reapply
```

명령은 각 저장소 항목을 읽고 해당 저장소에서 기록된 프로필을 다시
적용합니다.

```text
applied profile: /path/to/repository (alice)
```

`projects.json`이 없거나 저장소 항목이 없으면 성공 종료합니다.

```text
no repositories to reapply
```

추적된 경로가 사라졌거나 Git 저장소가 아니거나 기록된 저장소 루트와 다르게
해석되면 경고를 출력하고 `projects.json` 항목은 유지합니다.

```text
warning: repository /old/path/repository: missing
warning: repository /path/to/not-repository: not a git repository
warning: repository /path/to/repository/subdir: repository root mismatch
```

잘못된 JSON, 지원하지 않는 `projects.json` 버전, 잘못된 저장소 항목, 없는 프로필
파일, 잘못된 프로필 파일, 적용 실패는 오류로 보고되고 0이 아닌 상태 코드로
종료합니다. 오류가 있어도 다른 저장소 항목은 계속
처리합니다.

유효한 저장소를 다시 적용한 뒤 오래된 저장소 항목을 제거하려면 `--prune`을
사용합니다.

```sh
git ident reapply --prune
```

다른 저장소 항목에서 오류가 보고되어도 오래된 항목이 발견됐고
`projects.json`을 업데이트할 수 있을 만큼 유효하다면 pruning은 계속 실행될 수
있습니다.

오래된 항목이 있으면 명령이 확인을 요청합니다.

```text
Remove stale repositories from projects.json? [y/N]:
```

`y` 또는 `yes`만 오래된 항목을 제거합니다. 다른 답변이나 EOF는
`prune cancelled`를 출력하고 `projects.json`을 그대로 둡니다. 프로필 파일은
제거하지 않습니다.
