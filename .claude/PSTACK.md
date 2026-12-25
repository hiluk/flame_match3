# pstack в этом репозитории

Набор скилов [pstack](https://github.com/cursor/plugins/tree/main/pstack) Lauren Tan,
версия 0.15.51, лицензия MIT (`.claude/LICENSE`). Главный скил — `/poteto-mode`.

Скопировано из `harness/pstack/claude-code` репозитория `cursor/plugins`,
коммит `3f7f415a493a0d5d42c8a178469f0146e8e7f6a1`.

Это копия, а не плагин: облачные сессии Claude Code не подключают маркетплейсы
и плагины из репозитория, а обычные `.claude/skills` и `.claude/agents` загружают.

Отличия от оригинала:

- убраны тесты `statechart` и картинки руководства (около 7 МБ);
- убран скил `make-bot-ui`: он нужен только для ботов Cursor и ставит Tailscale через `curl | sudo sh`;
- в `agents/poteto-agent.md` убрана модель Cursor и исправлен путь к скилу;
- в `docs/harness/claude-code.md` убран префикс `pstack:` и добавлен раздел
  «In this repository»: ветка `dev` и инструменты, которых нет в облаке.

Обновление: скопировать новую версию той же папки, прочитать изменения
и повторить эти правки.
