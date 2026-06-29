# git-ident 설정 파일 상세 문서

[English](configuration.md) | 한국어

이 문서는 `git-ident`가 사용자 설정 디렉터리에 쓰는 파일을 설명합니다. 대부분의
사용자는 이 파일을 직접 편집할 필요가 없습니다.

> [!IMPORTANT]
> 직접 편집하기보다 `git ident add`, `git ident edit`, `git ident use`,
> `git ident unset`을 사용하는 것을 권장합니다. 파일을 직접 편집했다면 이후
> `git ident check`를 실행하세요.

## 프로필 파일

프로필은 프로필마다 하나의 JSON 파일로 저장됩니다.

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/profiles/<profile>.json
```

최소 프로필 구조는 다음과 같습니다.

```json
{
  "name": "Alice Kim",
  "email": "alice@example.com",
  "signingKey": "SHA256:1111111111111111111111111111111111111111111",
  "auth": {
    "provider": "gh",
    "host": "github.com",
    "user": "alice"
  }
}
```

이 JSON에서 `signingKey`는 프로필을 적용할 때 `git-ident`가 현재 SSH agent에서
공개 키를 선택하는 데 사용하는 SSH 공개 키 지문입니다. 개인 키가 아닙니다. 선택된
공개 키 literal은 저장소 로컬 Git 설정의 `user.signingKey=key::...`에만
기록됩니다.

## 저장소 추적

저장소 추적 상태는 다음 파일에 저장됩니다.

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/projects.json
```

호환성을 위해 공개 파일명과 top-level key는 여전히 `projects.json`과
`projects`이지만, 각 항목은 Git 저장소 루트를 의미합니다.

`gitConfigBackup`은 `git ident use`가 쓰며, `git ident unset`과
`scripts/uninstall`이 이전 저장소 로컬 Git 설정을 복구할 때
사용합니다.

서명 설정 백업에는 `gpg.format`, `user.signingKey`, `commit.gpgSign`,
`tag.gpgSign`이 포함됩니다. 그래서 `git ident unset`은 `git-ident`가 저장소를
관리하기 전에 있던 로컬 서명 설정을 복구할 수 있습니다. `git-ident`는
`gpg.ssh.defaultKeyCommand`를 쓰거나 복구하지 않습니다.

고장난 파일을 복구하는 경우가 아니라면 백업 데이터를 직접 편집하지 않는 편이
좋습니다.
