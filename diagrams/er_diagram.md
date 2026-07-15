# ER-диаграмма

Диаграмма отражает связи исполняемой схемы `core` из `sql/01_schema/001_create_tables.sql`.

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : places
    CATEGORIES o|--o{ CATEGORIES : contains
    CATEGORIES ||--o{ PRODUCTS : classifies
    MARKETING_CHANNELS o|--o{ ORDERS : attributes
    PROMOCODES o|--o{ ORDERS : discounts
    ORDERS ||--|{ ORDER_ITEMS : contains
    PRODUCTS ||--o{ ORDER_ITEMS : purchased_as
    ORDERS ||--o{ PAYMENTS : paid_by
    ORDERS ||--o| SHIPMENTS : fulfilled_by
    ORDER_ITEMS ||--o{ RETURNS : may_have

    CUSTOMERS {
        bigint customer_id PK
        varchar email UK
        timestamptz registered_at
    }
    CATEGORIES {
        bigint category_id PK
        bigint parent_category_id FK
        varchar category_name UK
    }
    PRODUCTS {
        bigint product_id PK
        bigint category_id FK
        varchar sku UK
        numeric retail_price
    }
    MARKETING_CHANNELS {
        bigint channel_id PK
        varchar channel_name UK
        varchar channel_type
    }
    PROMOCODES {
        bigint promocode_id PK
        varchar code UK
        varchar discount_type
        numeric discount_value
    }
    ORDERS {
        bigint order_id PK
        bigint customer_id FK
        bigint channel_id FK
        bigint promocode_id FK
        timestamptz order_date
        varchar order_status
    }
    ORDER_ITEMS {
        bigint order_item_id PK
        bigint order_id FK
        bigint product_id FK
        integer quantity
        numeric line_total
    }
    PAYMENTS {
        bigint payment_id PK
        bigint order_id FK
        varchar payment_status
        numeric amount
    }
    SHIPMENTS {
        bigint shipment_id PK
        bigint order_id FK,UK
        varchar shipment_status
    }
    RETURNS {
        bigint return_id PK
        bigint order_item_id FK
        integer quantity
        numeric refund_amount
    }
```

