# Словарь метрик

Единый контракт показателей для SQL-витрин, аналитических запросов и Power BI. Продажей признаётся заказ в статусе `paid`, `processing`, `shipped`, `delivered` или `refunded`. В выручке и возвратах учитываются только завершённые возвраты со статусом `refunded`; незавершённые заявки не уменьшают результат.

| ID | Мера Power BI | Формула | Источник | Бизнес-смысл |
|---|---|---|---|---|
| M01 | Revenue | `SUM(sales_revenue)` | `mart_sales` | Выручка после скидок, до завершённых возвратов. |
| M02 | Gross Revenue | `SUM(gross_revenue)` | `mart_sales` | Стоимость проданных товаров до скидок и возвратов. |
| M03 | Net Revenue | `SUM(net_revenue)` | `mart_sales` | Выручка после скидок и завершённых возвратов. |
| M04 | Orders | `DISTINCTCOUNT(order_id)` для признанных продаж | `mart_sales` | Количество коммерчески признанных заказов. |
| M05 | Items Sold | `SUM(sold_quantity)` | `mart_sales` | Проданные единицы до возвратов. |
| M06 | Average Order Value | `Net Revenue / Orders` | `mart_sales` | Средний чистый доход на признанный заказ. |
| M07 | Gross Profit | `SUM(gross_profit)` | `mart_sales` | Чистая выручка минус себестоимость невозвращённых единиц. |
| M08 | Gross Margin % | `Gross Profit / Net Revenue` | `mart_sales` | Доля валовой прибыли в чистой выручке. |
| M09 | MoM Growth % | `(Revenue month / prior month) - 1` | `mart_sales`, `Date` | Изменение чистой выручки месяц к месяцу. |
| M10 | YoY Growth % | `(Revenue period / prior year) - 1` | `mart_sales`, `Date` | Изменение чистой выручки к тому же периоду прошлого года. |
| M11 | New Customers | Клиенты с первой покупкой в выбранном периоде | `mart_customers` | Новые покупатели, впервые совершившие признанный заказ. |
| M12 | Returning Customers | Клиенты с двумя и более признанными заказами в текущем Date-контексте | `mart_customers`, `mart_sales`, `Date` | Покупатели, совершившие повторную покупку до выбранного отчётного cutoff. |
| M13 | Repeat Purchase Rate % | `Returning Customers / Purchasing Customers` в текущем Date-контексте | `mart_sales`, `Date` | Доля покупателей, вернувшихся за повторным заказом до выбранного cutoff. |
| M14 | Customer Lifetime Value | `Net Revenue / Purchasing Customers` в текущем Date-контексте | `mart_sales`, `Date` | Средняя накопленная чистая выручка на покупателя до выбранного cutoff. |
| M15 | Average Orders per Customer | `Orders / Purchasing Customers` в текущем Date-контексте | `mart_sales`, `Date` | Средняя частота признанных заказов среди покупателей до выбранного cutoff. |
| M16 | RFM Customers | `DISTINCTCOUNT(customer_id)` | `mart_customers` | Размер выбранного RFM-сегмента. |
| M17 | Product Revenue Rank | Ранг товара по `Net Revenue` | `mart_products`, `mart_sales` | Позиция товара по чистой выручке в текущем фильтре. |
| M18 | Product Profit Rank | Ранг товара по `Gross Profit` | `mart_products`, `mart_sales` | Позиция товара по валовой прибыли. |
| M19 | Category Revenue Share % | `Category Revenue / Selected Revenue` | `mart_sales` | Вклад категории в выбранную чистую выручку. |
| M20 | Product Return Rate % | `Returned Units / Sold Units` | `mart_sales` | Доля возвращённых единиц товара. |
| M21 | Slow-moving Products | Количество товаров с `is_slow_moving = true` | `mart_products` | Товары без продаж за последние 90 дней анализа. |
| M22 | Revenue by Channel | `SUM(net_revenue)` в контексте канала | `mart_marketing` | Чистая выручка, атрибутированная маркетинговому каналу. |
| M23 | Orders by Channel | `SUM(recognized_orders)` в контексте канала | `mart_marketing` | Признанные заказы, атрибутированные каналу. |
| M24 | AOV by Channel | `Revenue by Channel / Orders by Channel` | `mart_marketing` | Средний чек по каналу привлечения. |
| M25 | New Customers by Channel | `SUM(new_customers)` | `mart_marketing` | Клиенты, чья первая признанная покупка пришлась на канал. |
| M26 | Repeat Rate by Channel % | `Repeat Orders / Recognized Orders` | `mart_marketing` | Доля повторных заказов в канале. |
| M27 | Return Rate % | `SUM(returned_items) / SUM(sold_items)` | `mart_marketing` | Общая доля возвращённых единиц. |
| M28 | Return Amount | `SUM(return_amount)` | `mart_sales` | Сумма завершённых возвратов денег. |
| M29 | Cancel Rate % | `Cancelled Orders / Created Orders` | `mart_marketing` | Доля отменённых заказов. |
| M30 | Average Delivery Time | Взвешенное среднее дней доставки | `mart_marketing` | Средняя длительность завершённой доставки. |
| M31 | Payment Success Rate % | `Successful / Resolved Attempts` | `mart_marketing` | Доля завершённых попыток оплаты с финансово успешным исходом. |
| M32 | Cohort Active Customers | `DISTINCTCOUNT(customer_id)` для признанных продаж с переносом месяца и возраста из cohort grid | `Cohort Grid`, `mart_sales` | Покупатели когорты, совершившие признанную покупку в выбранном месяце жизни когорты; при отсутствии активности мера возвращает 0. |
| M33 | Cohort Size | `DISTINCTCOUNT(mart_customers[customer_id])` с переносом `Cohort Grid[Cohort Month]` | `Cohort Grid`, `mart_customers` | Все покупатели месяца первой признанной покупки; знаменатель не зависит от месяца повторной активности. |
| M34 | Cohort Retention % | `Cohort Active Customers / Cohort Size` | `Cohort Grid`, `mart_sales`, `mart_customers` | Доля исходной когорты, вернувшаяся за признанной покупкой через заданное число месяцев; месяцы без активности отображаются как 0%. |

## Правила интерпретации

- Денежные показатели хранятся в условных денежных единицах с точностью `numeric(14,2)`.
- `unit_cost` фиксируется в позиции заказа, поэтому историческая прибыль не меняется при обновлении текущей цены товара.
- `mart_sales` имеет гранулярность «одна позиция заказа»; количество заказов всегда считается через `DISTINCTCOUNT`/`COUNT(DISTINCT ...)`.
- Payment Success Rate исключает `pending` из знаменателя. Статусы `succeeded`, `partially_refunded` и `refunded` считаются финансово успешными завершёнными попытками.
- Дата анализа для RFM, ABC и slow-moving определяется максимальной датой признанной продажи плюс один день, а не системными часами.

Исполняемые определения находятся в [measures.dax](../powerbi/dax/measures.dax), а SQL-примеры — в каталоге [sql/04_analytics_queries](../sql/04_analytics_queries/).
