// Source: mart.mart_sales
let
    Source = PostgreSQL.Database(
        "localhost:5432",
        "ecommerce_analytics",
        [CreateNavigationProperties = false]
    ),
    MartSales = Source{[Schema = "mart", Item = "mart_sales"]}[Data]
in
    MartSales
