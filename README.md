# E-commerce Analytics Mart

End-to-end портфолио-проект аналитики интернет-магазина: от защищённой операционной схемы PostgreSQL и воспроизводимых данных до четырёх согласованных витрин, 45 бизнес-запросов и desktop-validated Power BI отчёта.

Проект отвечает на вопросы о выручке, прибыли, среднем чеке, удержании клиентов, RFM-сегментах, ABC-классификации, возвратах, эффективности каналов, оплатах и доставке. Отчётный период демо-набора — 2024–2025 годы. Один граничный заказ после перевода UTC-времени в московскую бизнес-дату хранится с датой 2026-01-01, но Power BI автоматически исключает незавершённый месяц из всех страниц. Набор содержит 8 000 заказов и 18 000 позиций.

## Что реализовано

- 10 связанных таблиц `core` с ограничениями, индексами и защитой конкурентных возвратов;
- детерминированный Python-генератор: 1 000 клиентов, 250 товаров, 8 000 заказов, 18 000 позиций, 8 400 оплат, 7 200 доставок и 500 возвратов;
- четыре PostgreSQL view: `mart_sales`, `mart_customers`, `mart_products`, `mart_marketing`;
- ровно 45 комментированных SQL-запросов: CTE, JOIN, FILTER, LAG, RANK, NTILE, running totals, cohort retention, RFM, ABC и seasonality;
- desktop-validated Power BI отчёт: 5 страниц, 30 visuals с пятью slicers, 34 DAX-меры, тема и cohort retention;
- Python-контракты, SQL-регрессии, reconciliation и CI на PostgreSQL 16.

## Архитектура

```mermaid
flowchart LR
    G[Python generator] --> C[CSV: data/processed]
    C --> S[(PostgreSQL core\n10 tables)]
    S --> M1[mart_sales\norder item]
    M1 --> M2[mart_customers\ncustomer]
    M1 --> M3[mart_products\nproduct]
    M1 --> M4[mart_marketing\nchannel x month]
    M1 --> Q[45 analytical queries]
    M2 --> Q
    M3 --> Q
    M4 --> Q
    M1 --> BI[Power BI\nM + 34 DAX measures]
    M2 --> BI
    M3 --> BI
    M4 --> BI
```

`core` сохраняет нормализованные события. Схема `mart` предоставляет устойчивые уровни детализации для аналитики и BI. Возвраты агрегируются до позиции заказа, а оплаты и доставки — до заказа, поэтому соединения не размножают финансовые показатели.

## Быстрый старт

Требования: Python 3.11+, PowerShell и PostgreSQL 15+ с `psql` **или** Docker с Compose. Команды выполняются из корня репозитория.

### Нативный PostgreSQL

Если PostgreSQL уже установлен и запущен, весь pipeline выполняется одной командой:

```powershell
./scripts/bootstrap_database.ps1
```

Скрипт безопасно запросит пароль администратора и пароль роли `analytics`, затем создаст базу `ecommerce_analytics`, сгенерирует данные, применит DDL и индексы, загрузит seed, построит четыре витрины и выполнит шесть SQL-наборов проверок. Пароли не записываются в репозиторий и не передаются в аргументах `psql`.

По умолчанию bootstrap останавливается, если целевая БД уже существует: seed очищает демонстрационные таблицы перед загрузкой. Осознанный повторный rebuild требует флага `-ResetData`. Пароль уже существующей роли не меняется; для его явной ротации предусмотрен отдельный флаг `-ResetRolePassword`. Системные роли и базы нельзя выбрать как цель.

Для неинтерактивного локального запуска пароли можно заранее передать только через переменные процесса `POSTGRES_ADMIN_PASSWORD` и `POSTGRES_PASSWORD`; не сохраняйте пароль администратора в `.env` или командной истории.

### Docker Compose

```powershell
Copy-Item .env.example .env
# Замените change_me в .env на уникальный локальный пароль.

python -m scripts.generate_demo_data
docker compose up -d --wait

docker compose exec -T -w /workspace postgres psql -U analytics -d ecommerce_analytics -v ON_ERROR_STOP=1 -f sql/02_seed/001_load_demo_data.sql

$marts = Get-ChildItem sql/03_marts/*.sql | Sort-Object Name
foreach ($mart in $marts) {
    docker compose exec -T -w /workspace postgres psql -U analytics -d ecommerce_analytics -v ON_ERROR_STOP=1 -f $mart.FullName.Replace((Get-Location).Path + '\', '').Replace('\', '/')
}
```

При первом создании volume контейнер сам применяет два DDL-файла из `sql/01_schema`. Если схема уже была создана старой версией проекта, сначала удалите только локальный demo-volume командой `docker compose down -v`, затем повторите запуск. Эта команда удаляет только демонстрационные данные текущего Compose-проекта.

Python-проверки запускаются отдельно; PostgreSQL integration tests уже входят в нативный bootstrap:

```powershell
python -m unittest discover -s tests -p "test_*.py" -v

$sqlTests = Get-ChildItem tests/sql/*.sql | Sort-Object Name
foreach ($test in $sqlTests) {
    docker compose exec -T -w /workspace postgres psql -U analytics -d ecommerce_analytics -v ON_ERROR_STOP=1 -f $test.FullName.Replace((Get-Location).Path + '\', '').Replace('\', '/')
}
```

Запросы Q01–Q45 находятся в [sql/04_analytics_queries](sql/04_analytics_queries/). Каждый файл можно выполнить через тот же `psql -f` или открыть в SQL-клиенте.

## Модель метрик

Ключевая формула:

```text
Net Revenue = quantity × unit_price − discount_amount − completed_refund_amount
Gross Profit = Net Revenue − cost_of_non_returned_units
```

Признанные продажи имеют статусы `paid`, `processing`, `shipped`, `delivered`, `refunded`; отменённые и созданные, но не оплаченные заказы дают нулевой финансовый вклад. `orders.order_status = 'refunded'` означает наличие завершённого возврата, а полный или частичный объём отражается отдельно в `payments.payment_status`. Историческая себестоимость берётся из `order_items.unit_cost`, а не из текущего каталога. Полные определения приведены в [словаре метрик](docs/metrics_dictionary.md).

## Power BI

Финальный файл [ecommerce_dashboard.pbix](powerbi/ecommerce_dashboard.pbix) содержит 5 страниц и 30 visuals, включая slicer на каждой странице. Модель загружает четыре витрины, использует динамическую Date table, 4 активные связи и 34 DAX-меры. Воспроизводимые исходники и порядок сборки описаны в [BUILD_GUIDE.md](powerbi/BUILD_GUIDE.md), а состав страниц — в [dashboard_description.md](docs/dashboard_description.md).

Отчёт desktop-validated в Power BI Desktop 17 июля 2026 года: refresh модели завершён, 4 бизнес-связи и 34 меры имеют состояние `Ready`, Date table покрывает все факты до 2026-01-01, а report-level фильтр `Is Complete Month = true` ограничивает визуализации последним завершённым месяцем — декабрём 2025 года. Cohort retention считается от месяца первой покупки. По одному скриншоту каждой страницы хранится в [powerbi/screenshots](powerbi/screenshots/).

## Структура

```text
sql/01_schema/             DDL и индексы
sql/02_seed/               загрузка CSV
sql/03_marts/              4 аналитические витрины
sql/04_analytics_queries/  Q01–Q45
scripts/                   детерминированный генератор
tests/                     Python- и PostgreSQL-проверки
powerbi/                   PBIX, 5 screenshots, M, DAX, тема, PBIDS
docs/                      схема, метрики, dashboard, резюме
```

## Проверки и ограничения среды

GitHub Actions поднимает PostgreSQL 16, генерирует и загружает данные, строит витрины, выполняет reconciliation и smoke-run всех 45 запросов. Локально Python-контракты проверяют PBIX layout, тему, скриншоты, DAX и SQL parser. Полный runtime PostgreSQL-прогон требует Docker или `psql`; Desktop-валидация уже выполнена для версии в репозитории.

Подробности модели: [ER-диаграмма](diagrams/er_diagram.md), [схема и витрины](docs/database_schema.md), [формулировки для портфолио](docs/resume_summary.md). Исходный замысел и критерии — в [PROJECT_PLAN.md](PROJECT_PLAN.md).
