
-- NIVEL 1
-- CREAR LAS TABLAS EXTERNAS

CREATE OR REPLACE EXTERNAL TABLE sprint3-analytics-carina-pesce.sprint3_bronze.transactions_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/transactions.csv'],
  field_delimiter = ';'
);

CREATE OR REPLACE EXTERNAL TABLE sprint3-analytics-carina-pesce.sprint3_bronze.companies_raw
(
  company_id STRING,
  company_name STRING,
  phone STRING,
  email STRING,
  country STRING,
  website STRING
)
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/companies.csv'],
  skip_leading_rows = 1
);


CREATE OR REPLACE EXTERNAL TABLE sprint3-analytics-carina-pesce.sprint3_bronze.american_users_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/american_users.csv']
);

CREATE OR REPLACE EXTERNAL TABLE sprint3-analytics-carina-pesce.sprint3_bronze.european_users_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/european_users.csv']
);

CREATE OR REPLACE EXTERNAL TABLE sprint3-analytics-carina-pesce.sprint3_bronze.credit_cards_raw
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/CRM/credit_cards.csv']
);


-- TAREA 4
CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_bronze.transactions_raw_native` AS
SELECT
  *
FROM
  `sprint3-analytics-carina-pesce.sprint3_bronze.transactions_raw`;

-- CONSULTAS PARA LAS PRUEBAS DE LA TAREA 4

SELECT * FROM sprint3_bronze.transactions_raw_native;
SELECT * FROM sprint3_bronze.transactions_raw_native LIMIT 10;
SELECT id FROM sprint3_bronze.transactions_raw_native;

SELECT * FROM sprint3_bronze.transactions_raw;


-- CONSULTAS PARA LAS PRUEBAS DE LA TAREA 5


SELECT DATE(TRANS.timestamp) AS fecha,ROUND(SUM(TRANS.amount),2) AS ingresos
FROM `sprint3_bronze.transactions_raw_native` AS TRANS
WHERE TRANS.timestamp >= TIMESTAMP('2021-01-01 00:00:00')
   AND TRANS.timestamp < TIMESTAMP('2022-01-01 00:00:00')
GROUP BY 1
ORDER BY 2 DESC
LIMIT 5;

--  otra forma 
/*
SELECT DATE(TRANS.timestamp) AS fecha,ROUND(SUM(TRANS.amount),2) AS ingresos
FROM `sprint3_bronze.transactions_raw_native` AS TRANS
WHERE TRANS.timestamp >= PARSE_TIMESTAMP('%Y-%m-%d %H:%M:%S', '2021-01-01 00:00:00')
   AND TRANS.timestamp < PARSE_TIMESTAMP('%Y-%m-%d %H:%M:%S', '2022-01-01 00:00:00')
GROUP BY 1
ORDER BY 2 DESC
LIMIT 5;*/

-- WHERE SUBSTR(CAST(TRANS.timestamp AS STRING), 1, 4) = '2021'

-- ////////////////////////////////////////
-- CONSULTAS PARA LAS PRUEBAS DE LA TAREA 6
-- Lista el nombre, país y fecha de las transacciones realizadas por empresas que realizaron operaciones entre 100 y 200 euros 
-- en alguna de estas fechas: 29-04-2015, 20-07-2018 o 13-03-2024.

SELECT company.company_name,company.country,DATE(transactio.timestamp) AS fecha,amount
FROM `sprint3_bronze.transactions_raw_native` as transactio
INNER JOIN `sprint3_bronze.companies_raw` as company
ON transactio.business_id=company.company_id
WHERE DATE(transactio.timestamp) in (date('2015-04-29'),date('2018-07-20'),date('2024-03-13'))
AND amount BETWEEN 100 AND 200
ORDER BY company_name;


-- nivel 2
-- ejercicio 1
-- SILVER

CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_silver.products_clean`
AS
SELECT
  id AS product_id,
  product_name AS name,
  CAST(REPLACE(warehouse_id, 'WH-', '') AS INT64) AS warehouse_id,
  price,
  colour,
  weight,
  category,
  brand,
  cost,
  launch_date
FROM `sprint3-analytics-carina-pesce.sprint3_bronze.products_raw`;

-- sprint3_silver.transactions_cleanque
-- NIVEL 2 - ejercicio 1

CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_silver.transactions_cleanque`
AS
SELECT
  id AS transaction_id,
  card_id,
  business_id,
  SAFE_CAST(timestamp AS TIMESTAMP) AS timestamp,
  IFNULL(SAFE_CAST(amount AS FLOAT64), 0) AS amount,
  declined,
  ARRAY(
    SELECT CAST(product_id AS INT64)
    FROM UNNEST(SPLIT(product_ids, ',')) AS product_id
  ) AS product_ids,
  user_id,
  SAFE_CAST(lat AS FLOAT64) AS lat,
  SAFE_CAST(longitude AS FLOAT64) AS longitude
FROM `sprint3_bronze.transactions_raw_native`;

-- NIVEL 2 - Ejercicio 3 Crea la mesa sprint3_silver.users_combined.
-- Utiliza UNION ALL para unificar a los usuarios de EE.UU. y Europa en una única lista maestra.
-- Añade una columna calculada origin para saber de dónde vienen
--
CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_silver.users_combined`
AS
SELECT
  id AS user_id,
  name,
  surname,
  phone,
  email,
  PARSE_DATE('%b %d, %Y', birth_date) AS birth_date,
  country,
  city,
  postal_code,
  address,
  'USA' AS origin
FROM `sprint3_bronze.american_users_raw`
UNION ALL
SELECT
  id AS user_id,
  name,
  surname,
  phone,
  email,
  PARSE_DATE('%b %d, %Y', birth_date) AS birth_date,
  country,
  city,
  postal_code,
  address,
  'EUROPA' AS origin
FROM `sprint3_bronze.european_users_raw`;

-- Ejercicio 4:
-- pasamos a Silver las tablas de comania y Trajeta de credito
CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_silver.companies_clean`
AS
SELECT *
FROM `sprint3_bronze.companies_raw`;

CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_silver.credit_cards_clean`
AS
SELECT id as card_id, user_id, iban, pan, pin, cvv, track1, track2,
expiring_date
FROM `sprint3-analytics-carina-pesce.sprint3_bronze.credit_cards_raw`;

-- NIVEL 3
-- CREACION DE LA VISTA  Ejercicio 1: La Vista de Marketing (Lógica de Negocio)
/*Crea una vista llamada sprint3_gold.v_marketing_kpis que muestre la siguiente información para cada compañía:
» Nombre de la compañía, Teléfono y País (origen: companies_clean).
» Media de compra (AVG(amount) de transactions_clean).
» Clasificación de Cliente (Lógica) :
Crea una columna calculada llamada client_tier.
Si la media de compra es superior a 260 € , etiqueta como "Premium" .
Si es igual o inferior, etiqueta como "Standard" .
👉 Entrega:
Realiza una consulta SELECT *sobre tu nueva vista, ordenando los resultados para que aparezcan primero los clientes "Premium" y, dentro de éstos, los que tengan mayor promedio de compra.*/

CREATE OR REPLACE VIEW `sprint3-analytics-carina-pesce.sprint3_gold.v_marketing_kpis`
AS
SELECT
  C.company_name,
  c.phone,
  c.country,
  ROUND(AVG(T.amount), 2) AS media_compra,
  IF(avg(T.amount) > 260, 'Premium', 'Standard') AS client_tier
FROM `sprint3_silver.transactions_cleanque` AS T
INNER JOIN `sprint3_silver.companies_clean` AS C
  ON c.company_id = T.business_id
GROUP BY C.company_name, c.phone, c.country;

-- COMPROBAR LA VISTA
SELECT * FROM `sprint3-analytics-carina-pesce.sprint3_gold.v_marketing_kpis`
ORDER BY
  client_tier ASC,
  media_compra DESC;


-- NIVEL 3
-- EJERCICIO 2

/*Crea la tabla sprint3_gold.product_sales_ranking que contenga el inventario completo de productos y cuántas veces se ha vendido cada uno.
 Requisitos del Informe:
» Detalle del Producto : Debe incluir product_id, name, price y color (vienen de la tabla products_clean).
» Métrica de Negocio : Una columna nueva total_sold que cuente cuántas veces aparece este producto en las transacciones.
» Integridad : Deben aparecer todos los productos, incluso los que tienen 0 ventas (quizás es necesario descatalogarlos).*/

CREATE OR REPLACE TABLE `sprint3-analytics-carina-pesce.sprint3_gold.product_sales_ranking`
AS
SELECT  P.product_id, P.name, P.price, P.colour, COUNT(v.product_id) AS total_sold
FROM `sprint3_silver.products_clean` AS P
LEFT JOIN
  ( SELECT * FROM
      `sprint3_silver.transactions_cleanque` AS T,
      UNNEST(T.product_ids) AS product_id
  ) AS V
ON P.product_id=V.product_id
GROUP BY P.product_id, P.name, P.price, P.colour
ORDER BY total_sold DESC;


SELECT *
FROM `sprint3-analytics-carina-pesce.sprint3_gold.product_sales_ranking`
ORDER BY total_sold DESC;
