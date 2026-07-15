// Source: mart.mart_products
let
    Source = PostgreSQL.Database(
        "localhost:5432",
        "ecommerce_analytics",
        [CreateNavigationProperties = false]
    ),
    MartProducts = Source{[Schema = "mart", Item = "mart_products"]}[Data]
in
    MartProducts
