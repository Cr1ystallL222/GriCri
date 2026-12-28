# GriCri Studio

Репозиторий совместной разработки игры.

## Документация

- [AGENTS.md](./AGENTS.md) — общие правила для ИИ-агентов (Antigravity и Codex)
- [docs/GDD.md](./docs/GDD.md) — дизайн-документ игры (жанр, кор-луп, MVP)
- [docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md) — стек, структура проекта и зоны ответственности
- [docs/TASKS.md](./docs/TASKS.md) — трекер задач

## Быстрый старт по Git для двоих

1. Перед новой задачей обновите `main`:
   ```bash
   git checkout main
   git pull origin main
   ```
2. Создайте ветку под задачу:
   ```bash
   git checkout -b feat/short-task-name
   ```
3. Делайте небольшие коммиты и сливайте в `main` через Pull Request (или `git merge`), чтобы не копить конфликты.

## Следующие шаги

1. Привязать удалённый репозиторий (GitHub / GitLab):
   ```bash
   git remote add origin <URL_РЕПОЗИТОРИЯ>
   git push -u origin main
   ```
2. Вместе с напарником заполнить `docs/GDD.md` (жанр, идея, движок, MVP).
3. Обновить `docs/ARCHITECTURE.md`, `AGENTS.md` и `.gitignore` под выбранный движок.
