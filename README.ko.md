# git-ident

한국어 | [English](README.md)

`git-ident`는 여러 Git 저장소에서 서로 다른 커밋 식별 정보와 GitHub 계정을
안전하게 전환하기 위한 Git 서브커맨드입니다. 프로필에는 커밋 메타데이터(이름,
이메일), SSH 서명 키 지문, GitHub 인증 사용자를 저장합니다.
`git ident use <profile>`를 실행하면 현재 저장소의 로컬 Git 설정에만
적용됩니다.

전역 Git 설정은 변경하지 않습니다. 저장소별 선택을 추적해 나중에 다시 적용하거나
원래 로컬 설정으로 복구할 수 있습니다.

회사 저장소와 개인 저장소처럼 서로 다른 커밋 작성자, 서명 키, GitHub 계정을
써야 하는 저장소를 함께 다룰 때 유용합니다.

> [!IMPORTANT]
> - `git-ident`는 전역 Git 설정을 변경하지 않습니다.
> - SSH 서명은 현재 SSH agent에서 사용할 수 있는 키를 사용합니다.
> - `git-ident`는 개인 키나 GitHub 토큰을 저장하지 않습니다.
> - 일반 `gh` 명령은 선택된 프로필을 사용하지 않습니다. 이 경우
>   `git ident gh <args>`를 사용하세요.

## 목차

- [빠른 시작](#빠른-시작)
- [인증과 안전](#인증과-안전)
- [요구 사항](#요구-사항)
- [설치 없이 사용해 보기](#설치-없이-사용해-보기)
- [설치](#설치)
- [핵심 사용 흐름](#핵심-사용-흐름)
- [더 자세히 보기](#더-자세히-보기)
- [문제 해결](#문제-해결)
- [제거](#제거)
- [개발](#개발)

## 빠른 시작

프로필을 만들기 전에 서명 키를 SSH agent에 올리고 `SHA256:...` 지문 값을
확인하세요.

```sh
ssh-add -l -E sha256
```

```sh
git ident add alice
cd /path/to/repository
git ident use alice
git ident status
git commit -S -m "Your commit message"
git ident unset
```

`git ident use`는 현재 저장소만 설정합니다. `git ident unset`은
`git-ident`가 해당 저장소를 처음 관리하기 전에 있던 저장소 로컬 Git 설정 값을
복구합니다.

각 명령의 자세한 동작, 옵션, 출력 예시, 실패 조건은
[명령 상세 문서](docs/commands.ko.md)를 참고하세요. 설치 후에는 로컬 매뉴얼
페이지도 볼 수 있습니다.

```sh
man git-ident
```

## 인증과 안전

**저장소별 설정:** `git ident use <profile>`은 현재 저장소의 로컬 Git 설정만
변경합니다.

**SSH 서명:** 프로필에는 SSH 서명 키 지문만 저장되고 개인 키는 저장되지
않습니다. `git ident use <profile>`를 실행할 때 일치하는 키를 SSH agent에서
사용할 수 있어야 합니다. `git-ident`는 공개 키를 저장소 로컬 Git 설정에
기록하지만, SSH agent, keychain, credential store는 관리하지 않습니다.

**원격 인증:** GitHub HTTPS 원격 저장소를 사용하는 저장소에서는 선택한 프로필의
GitHub 계정으로 `git push`, `git fetch`, `git pull`을 사용할 수 있게 설정합니다.
SSH 원격 저장소나 GitHub가 아닌 원격 저장소에서는 원격 인증은 기존 SSH/Git 설정이
계속 관리하고, 커밋 작성자와 SSH 서명 설정은 저장소별로 적용됩니다.

**GitHub CLI와 자동화:** 일반 `gh` 명령은 기존 GitHub CLI 인증 상태를
사용합니다. 현재 저장소에 선택된 프로필로 GitHub CLI를 실행하려면 다음 명령을
사용합니다.

```sh
git ident gh pr create
```

> [!WARNING]
> 자동화에서 저장소의 GitHub 작업을 실행할 때는 `git ident gh <args>`를
> 사용하세요. 일반 `gh`는 다른 GitHub 계정을 사용해 pull request, issue,
> release 같은 되돌리기 어려운 변경을 잘못된 식별 정보로 만들 수 있습니다.
> `git ident gh <args>`가 실패하면 일반 `gh`로 대체 실행하지 말고 멈춘 뒤
> 선택된 프로필이나 GitHub 인증을 고치세요. 자세한 내용은
> [자동화와 에이전트 안전](docs/automation.ko.md)을 참고하세요.

**Linked worktree:** linked worktree에서는 프로필 파일이 이미 있어도 선택된
프로필이 없을 수 있습니다. 에이전트와 자동화 지침은
[자동화와 에이전트 안전](docs/automation.ko.md)을 참고하세요.

## 요구 사항

- Git
- 아래 지원 플랫폼에 해당하는 macOS 또는 Linux
- `gh`: 저장소에 HTTPS GitHub `origin.url` 또는 `origin.pushurl`이 있거나
  `git ident gh <args>`를 사용할 때 필요

지원되는 macOS와 Linux 플랫폼에서는 이 저장소에 포함된 jq 1.8.1 바이너리를
사용합니다. `git ident`는 호스트 `jq`를 `PATH`에서 찾거나 실행하지 않습니다.

지원 플랫폼:

- macOS arm64 and amd64
- Linux arm64 and amd64

## 설치 없이 사용해 보기

```sh
PATH="$PWD/bin:$PATH" git-ident --help
```

이 방식은 설치만 생략할 뿐, `git ident add`, `git ident use` 같은 명령도
그대로 사용할 수 있습니다.

`git ident`를 명령 없이 실행하면 usage와 help hint를 출력하고 상태 코드 1로
종료합니다.

```text
usage: git ident <command> [profile]
hint: run git ident --help
```

## 설치

```sh
./scripts/install
```

설치 스크립트는 기본적으로 다음 symlink를 생성합니다.

```text
~/.local/bin/git-ident -> <repo>/bin/git-ident
~/.local/share/man/man1/git-ident.1 -> <repo>/share/man/man1/git-ident.1
```

선택: `~/.local/bin`이 셸 `PATH`에 없다면 셸 프로필에 다음 줄을
추가하세요.

```sh
export PATH="$HOME/.local/bin:$PATH"
```

`git-ident --help`는 내장 명령 도움말을 출력합니다. Git을 통해 실행하는
`git ident --help`는 매뉴얼 페이지로 연결될 수 있습니다.

선택: `man git-ident`가 설치된 매뉴얼 페이지를 찾지 못한다면 셸 프로필에
다음 줄을 추가하세요.

```sh
export MANPATH="$HOME/.local/share/man:${MANPATH:-}"
```

선택: 다른 사용자 소유 디렉터리에 설치하고 싶다면 실행 파일에는 `BINDIR`를,
매뉴얼 페이지에는 `MANDIR`를 사용할 수 있습니다.

```sh
BINDIR="$HOME/bin" MANDIR="$HOME/share/man" ./scripts/install
BINDIR="$HOME/bin" MANDIR="$HOME/share/man" ./scripts/uninstall
```

## 핵심 사용 흐름

프로필 생성:

```sh
git ident add alice
```

저장소 안에서 적용:

```sh
cd /path/to/repository
git ident use alice
```

현재 선택 확인:

```sh
git ident current
git ident status
```

이전 저장소 로컬 Git 설정 복구:

```sh
git ident unset
```

프로필 파일을 수정했거나 다른 머신으로 옮긴 뒤 추적된 저장소에 다시 적용:

```sh
git ident reapply
git ident check
```

## 더 자세히 보기

- [명령 상세 문서](docs/commands.ko.md): 명령 동작, 옵션, 출력 예시, 실패 조건
- [설정 파일 상세 문서](docs/configuration.ko.md): 프로필 파일과 저장소 백업이
  저장되는 위치, 직접 편집할 때 주의할 점

## 문제 해결

- `git ident use`가 `HTTPS origin uses a different GitHub user`로 실패하는
  경우: HTTPS 원격 URL에 `https://bob@github.com/owner/repo.git` 같은
  사용자 이름이 들어 있습니다. URL에서 사용자 이름을 제거하거나 GitHub 인증
  사용자가 `bob`인 프로필을 사용하세요.
- `git@github.com:owner/repo.git` 같은 SSH 원격 저장소도 선택된 프로필의 커밋
  작성자와 SSH 서명 설정을 적용받습니다. SSH 인증은 평소 SSH 설정이 계속
  관리합니다.
- `git ident use`가 SSH agent를 사용할 수 없거나 서명 키 지문을 찾지 못해
  실패하면 SSH agent가 실행 중인지, `ssh-add -l -E sha256`에 해당 키가
  보이는지, Git을 실행하는 환경에서 SSH agent를 사용할 수 있는지 확인하세요.
- `git ident check`가 오래된 저장소를 보고하면 `git ident reapply --prune`을
  실행하고 프롬프트를 확인해 오래된 저장소 항목을 `projects.json`에서
  제거하세요.
- `remove --force` 후 `git ident check`가 없는 프로필을 보고하면 프로필을 다시
  만들거나, 해당 저장소에서 다른 프로필로 `git ident use <profile>`을
  실행하거나, 해당 저장소 안에서 `git ident unset`을 실행해 백업된 로컬 Git
  설정을 복구하세요.

## 제거

```sh
./scripts/uninstall
```

제거 스크립트는 설치된 symlink를 제거하고, `projects.json`의 백업으로 저장소
로컬 Git 설정을 복구한 뒤,
`${XDG_CONFIG_HOME:-$HOME/.config}/git-ident` 설정 디렉터리를 제거합니다.

`~/.local/bin` 또는 `~/.local/share` 같은 공유 상위 디렉터리는 제거하지 않고,
이 저장소 안의 bundled jq 바이너리도 제거하지 않습니다.

## 개발

개발 문서는 [docs/dev](docs/dev)에 있습니다.
