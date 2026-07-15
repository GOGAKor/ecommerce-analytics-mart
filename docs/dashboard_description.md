# Power BI dashboard specification

Спецификация описывает пять страниц отчёта и служит проверяемым макетом сборки. Исходники подключения, Power Query, DAX и темы находятся в `powerbi/`. Отчёт **not visually validated**: в среде разработки нет Power BI Desktop, поэтому `.pbix` и скриншоты должны быть созданы только после прохождения Desktop-чеклиста.

Общие slicers: период, категория, город и маркетинговый канал. Период синхронизируется между страницами; остальные фильтры синхронизируются только там, где соответствующее поле присутствует в модели. Interactions: выбор точки графика или строки таблицы фильтрует связанные visuals, KPI-карточки не должны фильтровать другие элементы.

## Page 1 — Overview

Бизнес-вопрос: каков общий результат магазина и его динамика?

- Visuals: KPI cards `Net Revenue`, `Orders`, `Average Order Value`, `Gross Profit`, `Gross Margin %`, `YoY Growth %`.
- Visuals: line chart выручки и прибыли по месяцу; clustered bar chart по категориям; map/bar по городам.
- Slicers: период, категория, город.
- Interactions: категория и город перекрёстно фильтруют временной ряд и карточки.

## Page 2 — Sales Analysis

Бизнес-вопрос: когда и где растут продажи, средний чек и маржинальность?

- Visuals: monthly combo chart `Net Revenue` + `Orders`; line chart `MoM Growth %`; matrix год × месяц; funnel по статусам заказа.
- Visuals: decomposition table по городу, категории и бренду с выручкой, AOV и прибылью.
- Slicers: период, статус, город, категория, бренд.
- Interactions: выбор месяца ограничивает все детальные visuals страницы.

## Page 3 — Products

Бизнес-вопрос: какие товары формируют результат и где есть риск возврата или залеживания?

- Visuals: scatter `Net Revenue` × `Gross Margin %` с размером по `Items Sold`; bar top products; treemap категорий.
- Visuals: ABC matrix, таблица slow-moving товаров, рейтинг возвратов.
- Slicers: период, категория, бренд, ABC class, active flag.
- Interactions: выбор ABC-класса и категории фильтрует рейтинги и scatter.

## Page 4 — Customers

Бизнес-вопрос: кто покупает, возвращается и создаёт долгосрочную ценность?

- Visuals: KPI cards `New Customers`, `Returning Customers`, `Repeat Purchase Rate %`, `Customer Lifetime Value`.
- Visuals: RFM segment bar, cohort retention heatmap, geography table, top customers table.
- Slicers: период первой покупки, RFM segment, регион, acquisition channel.
- Interactions: RFM-сегмент фильтрует клиентские таблицы; cohort cell показывает соответствующих активных клиентов.

## Page 5 — Marketing & Operations

Бизнес-вопрос: какие каналы приводят качественные заказы и где возникают операционные потери?

- Visuals: channel matrix с `Revenue by Channel`, `Orders by Channel`, `AOV by Channel`, `New Customers by Channel`.
- Visuals: monthly channel trend; KPI cards `Cancel Rate %`, `Return Rate %`, `Payment Success Rate %`, `Average Delivery Time`.
- Visuals: cancellation/return comparison и delivery trend.
- Slicers: период и канал.
- Interactions: выбор канала фильтрует только совместимые channel/month visuals; операционные показатели читаются из `mart_marketing`.

## Validation and screenshots

Desktop validation должна подтвердить refresh, связи, сортировку месяцев, форматы валют/процентов, пустые состояния и совпадение ключевых KPI с SQL. После проверки сохранить `powerbi/ecommerce_dashboard.pbix` и по одному screenshot для каждой страницы. Полный порядок сборки — в [BUILD_GUIDE.md](../powerbi/BUILD_GUIDE.md).
