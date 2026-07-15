// Source: mart.mart_customers
let
    Source = PostgreSQL.Database(
        "localhost:5432",
        "ecommerce_analytics",
        [CreateNavigationProperties = false]
    ),
    MartCustomers = Source{[Schema = "mart", Item = "mart_customers"]}[Data]
in
    MartCustomers
