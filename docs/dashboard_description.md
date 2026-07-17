# Power BI dashboard specification

Спецификация описывает пять страниц отчёта и служит проверяемым макетом сборки. Исходники подключения, Power Query, DAX и темы находятся в `powerbi/`. Файл `powerbi/ecommerce_dashboard.pbix` desktop-validated 2026-07-17; скриншоты всех страниц хранятся в `powerbi/screenshots/`.

Каждая страница содержит 4 KPI-карточки, один основной аналитический visual и один slicer. Interactions стандартные для Power BI: выбор в slicer фильтрует все совместимые visuals текущей страницы. Report-level фильтр `Date[Is Complete Month] = true` исключает незавершённый последний месяц со всех пяти страниц.

## Page 1 — Overview

Бизнес-вопрос: каков общий результат магазина и его динамика?

- Visuals: KPI cards `Net Revenue`, `Orders`, `Average Order Value`, `Gross Profit`; line chart `Net Revenue` by `Date[Month]`.
- Slicer: `Date[Month]`.
- Interactions: месяц фильтрует карточки и временной ряд.

## Page 2 — Sales Analysis

Бизнес-вопрос: когда и где растут продажи, средний чек и маржинальность?

- Visuals: KPI cards `MoM Growth %`, `YoY Growth %`, `Product Return Rate %`, `Cancel Rate %`; line and clustered-column combo chart by `Date[Month]`, with `Net Revenue` on the primary column axis and `Orders` on the secondary line axis.
- Slicer: `Date[Month]`.
- Interactions: месяц пересчитывает темпы роста, возвраты, отмены и график.

## Page 3 — Products

Бизнес-вопрос: какие товары формируют результат и где есть риск возврата или залеживания?

- Visuals: KPI cards `Net Revenue`, `Gross Profit`, `Items Sold`, `Product Return Rate %`; clustered bar chart `Net Revenue` + `Gross Profit` by `category_name`.
- Slicer: `mart_products[category_name]`.
- Interactions: категория фильтрует карточки и сравнение выручки с прибылью.

## Page 4 — Customers

Бизнес-вопрос: кто покупает, возвращается и создаёт долгосрочную ценность?

- Visuals: KPI cards `New Customers`, `Returning Customers`, `Customer Lifetime Value`, `Average Orders per Customer`; matrix `Cohort Grid[Cohort Month]` × `Cohort Grid[Cohort Age Months]` with `Cohort Retention %`.
- Slicer: `mart_customers[customer_segment]`.
- Interactions: RFM-сегмент фильтрует KPI и cohort-матрицу через связь клиентов с продажами.

## Page 5 — Marketing & Operations

Бизнес-вопрос: какие каналы приводят качественные заказы и где возникают операционные потери?

- Visuals: KPI cards `Revenue by Channel`, `Orders by Channel`, `Payment Success Rate %`, `Average Delivery Time`; line and clustered-column combo chart by `channel_name`, with `Revenue by Channel` on the primary column axis and `Orders by Channel` on the secondary line axis.
- Slicer: `mart_marketing[channel_name]`.
- Interactions: выбор канала фильтрует карточки и канальный bar chart; все метрики берутся из `mart_marketing`.

## Validation and screenshots

Desktop validation подтвердила refresh, 4 активные связи, 34 меры без DAX-ошибок, 30 visuals, 5 slicers, тему и ключевые KPI. Cohort-проверка показала 24 когорты, полный grid из 300 cohort-age ячеек до декабря 2025 года и отсутствие retention выше 100%. Date table динамически расширена до конца 2026 года и сохраняет максимальную дату факта 2026-01-01, но глобальный фильтр завершённых месяцев ограничивает все визуализации и KPI датой 2025-12-31. Полный порядок сборки — в [BUILD_GUIDE.md](../powerbi/BUILD_GUIDE.md).
