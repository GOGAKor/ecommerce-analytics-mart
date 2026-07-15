# E-commerce Analytics Mart

Учебный end-to-end проект аналитической витрины интернет-магазина на PostgreSQL и Power BI. Проект показывает путь от операционной модели данных до проверенных SQL-витрин, бизнес-метрик и интерактивного дашборда.

## Что будет в проекте

- нормализованная PostgreSQL-схема интернет-магазина;
- воспроизводимые демонстрационные данные за 12–24 месяца;
- витрины продаж, клиентов, товаров и маркетинга;
- 40+ аналитических SQL-запросов с `JOIN`, CTE и оконными функциями;
- Power BI дашборд и его скриншоты;
- автоматические проверки DDL, данных и метрик.

## Стек

PostgreSQL 16, SQL, Python (только тесты и генерация данных), Power BI, Docker Compose и GitHub Actions.

## Быстрый старт

1. Скопируйте `.env.example` в `.env` и замените демонстрационный пароль.
2. Запустите PostgreSQL: `docker compose up -d`.
3. При первом запуске контейнер автоматически применит схему из `sql/01_schema`.
4. Запустите локальные контрактные тесты: `python -m unittest discover -s tests -p "test_*.py" -v`.

Для полной проверки DDL выполните SQL-тесты внутри запущенного контейнера:

```powershell
Get-Content -Raw tests/sql/001_schema_smoke.sql | docker compose exec -T postgres psql -U analytics -d ecommerce_analytics
Get-Content -Raw tests/sql/002_schema_constraints.sql | docker compose exec -T postgres psql -U analytics -d ecommerce_analytics
Get-Content -Raw tests/sql/003_review_invariants.sql | docker compose exec -T postgres psql -U analytics -d ecommerce_analytics
```

Подробное описание целей и этапов находится в [PROJECT_PLAN.md](PROJECT_PLAN.md).

## Статус

Готова первая версия операционной схемы PostgreSQL: 10 связанных таблиц, бизнес-ограничения, индексы, ER-диаграмма и автоматические проверки. Следующий этап — воспроизводимые демонстрационные данные.
