// Source: mart.mart_marketing
let
    Source = PostgreSQL.Database(
        "localhost:5432",
        "ecommerce_analytics",
        [CreateNavigationProperties = false]
    ),
    MartMarketing = Source{[Schema = "mart", Item = "mart_marketing"]}[Data]
in
    MartMarketing
