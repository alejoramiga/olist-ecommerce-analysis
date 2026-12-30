-- ============================================================================
-- sql/staging.sql · Capa limpia del análisis de e-commerce de Olist
-- ----------------------------------------------------------------------------
-- Construye, sobre los 9 CSV crudos de Kaggle, tres capas de vistas en DuckDB:
--
--   1. raw_*   Una vista por archivo, con tipos explícitos y sin limpieza.
--   2. stg_*   Una vista por entidad, con grano declarado y las decisiones de
--              limpieza del notebook 02 aplicadas (mapa D1–D15 al final).
--   3. vw_*    Vistas de análisis, listas para los incrementos 4 a 6.
--
-- En el centro está stg_orders_enriquecidos: una fila por pedido con cliente,
-- estado, ítems, pagos, reseña, categoría principal, días de entrega, días
-- prometidos y días de retraso. Todo lo demás cuelga de ahí.
--
-- Uso desde DuckDB (CLI o Python):
--
--     SET VARIABLE data_path = 'data';   -- carpeta con los 9 CSV
--     .read sql/staging.sql              -- o ejecutar el archivo completo
--
-- `notebooks/03_capa_limpia.ipynb` hace exactamente eso y verifica las cifras
-- contra la auditoría del notebook 02.
--
-- Convenciones:
--   · Dinero en DECIMAL(12,2), en reales (BRL) corrientes, sin ajustar por
--     inflación (D12).
--   · Fechas en TIMESTAMP sin zona horaria, hora local de Brasil (D13).
--   · Duraciones en días y calculadas sobre DATE, no sobre la hora. Por eso
--     "tarde" es entregar un día después del día prometido, no después de la
--     hora exacta: la fecha estimada viene a medianoche y comparar timestamps
--     contaría como tarde cualquier entrega del mismo día.
--   · Los nombres de columna del origen se conservan tal cual, incluidos los
--     dos con error de origen (D14).
-- ============================================================================


-- ============================================================================
-- 1. CAPA CRUDA TIPADA (raw_*)
-- ----------------------------------------------------------------------------
-- Grano = el del archivo original. Sin filtros ni deduplicación: lo que sigue
-- en este archivo se apoya en que estas vistas son fieles a la fuente.
-- ============================================================================

-- 99.441 filas · grano: una fila por pedido (order_id)
CREATE OR REPLACE VIEW raw_orders AS
SELECT
    order_id::VARCHAR                AS order_id,
    customer_id::VARCHAR             AS customer_id,
    order_status::VARCHAR            AS order_status,
    order_purchase_timestamp::TIMESTAMP          AS order_purchase_timestamp,
    order_approved_at::TIMESTAMP                 AS order_approved_at,
    order_delivered_carrier_date::TIMESTAMP      AS order_delivered_carrier_date,
    order_delivered_customer_date::TIMESTAMP     AS order_delivered_customer_date,
    order_estimated_delivery_date::TIMESTAMP     AS order_estimated_delivery_date
FROM read_csv(getvariable('data_path') || '/olist_orders_dataset.csv', header = true);

-- 112.650 filas · grano: una fila por ítem (order_id, order_item_id)
CREATE OR REPLACE VIEW raw_order_items AS
SELECT
    order_id::VARCHAR          AS order_id,
    order_item_id::INTEGER     AS order_item_id,
    product_id::VARCHAR        AS product_id,
    seller_id::VARCHAR         AS seller_id,
    shipping_limit_date::TIMESTAMP AS shipping_limit_date,
    price::DECIMAL(12, 2)      AS price,
    freight_value::DECIMAL(12, 2) AS freight_value
FROM read_csv(getvariable('data_path') || '/olist_order_items_dataset.csv', header = true);

-- 103.886 filas · grano: una fila por pago (order_id, payment_sequential)
CREATE OR REPLACE VIEW raw_payments AS
SELECT
    order_id::VARCHAR            AS order_id,
    payment_sequential::INTEGER  AS payment_sequential,
    payment_type::VARCHAR        AS payment_type,
    payment_installments::INTEGER AS payment_installments,
    payment_value::DECIMAL(12, 2) AS payment_value
FROM read_csv(getvariable('data_path') || '/olist_order_payments_dataset.csv', header = true);

-- 99.224 filas · grano: una fila por review_id, salvo duplicados (ver D7)
CREATE OR REPLACE VIEW raw_reviews AS
SELECT
    review_id::VARCHAR               AS review_id,
    order_id::VARCHAR                AS order_id,
    review_score::INTEGER            AS review_score,
    review_comment_title::VARCHAR    AS review_comment_title,
    review_comment_message::VARCHAR  AS review_comment_message,
    review_creation_date::TIMESTAMP  AS review_creation_date,
    review_answer_timestamp::TIMESTAMP AS review_answer_timestamp
FROM read_csv(getvariable('data_path') || '/olist_order_reviews_dataset.csv', header = true);

-- 99.441 filas · grano: una fila por customer_id (que es un pedido, no una persona)
CREATE OR REPLACE VIEW raw_customers AS
SELECT
    customer_id::VARCHAR              AS customer_id,
    customer_unique_id::VARCHAR       AS customer_unique_id,
    customer_zip_code_prefix::VARCHAR AS customer_zip_code_prefix,
    customer_city::VARCHAR            AS customer_city,
    customer_state::VARCHAR           AS customer_state
FROM read_csv(getvariable('data_path') || '/olist_customers_dataset.csv', header = true);

-- 32.951 filas · grano: una fila por product_id
-- product_name_lenght y product_description_lenght vienen así del origen (D14).
CREATE OR REPLACE VIEW raw_products AS
SELECT
    product_id::VARCHAR                  AS product_id,
    product_category_name::VARCHAR       AS product_category_name,
    product_name_lenght::INTEGER         AS product_name_lenght,
    product_description_lenght::INTEGER  AS product_description_lenght,
    product_photos_qty::INTEGER          AS product_photos_qty,
    product_weight_g::INTEGER            AS product_weight_g,
    product_length_cm::INTEGER           AS product_length_cm,
    product_height_cm::INTEGER           AS product_height_cm,
    product_width_cm::INTEGER            AS product_width_cm
FROM read_csv(getvariable('data_path') || '/olist_products_dataset.csv', header = true);

-- 3.095 filas · grano: una fila por seller_id
CREATE OR REPLACE VIEW raw_sellers AS
SELECT
    seller_id::VARCHAR              AS seller_id,
    seller_zip_code_prefix::VARCHAR AS seller_zip_code_prefix,
    seller_city::VARCHAR            AS seller_city,
    seller_state::VARCHAR           AS seller_state
FROM read_csv(getvariable('data_path') || '/olist_sellers_dataset.csv', header = true);

-- 1.000.163 filas · grano: código postal por coordenada (no por código postal)
CREATE OR REPLACE VIEW raw_geolocation AS
SELECT
    geolocation_zip_code_prefix::VARCHAR AS geolocation_zip_code_prefix,
    geolocation_lat::DOUBLE              AS geolocation_lat,
    geolocation_lng::DOUBLE              AS geolocation_lng,
    geolocation_city::VARCHAR            AS geolocation_city,
    geolocation_state::VARCHAR           AS geolocation_state
FROM read_csv(getvariable('data_path') || '/olist_geolocation_dataset.csv', header = true);

-- 71 filas · grano: una fila por categoría (portugués → inglés)
CREATE OR REPLACE VIEW raw_category_translation AS
SELECT
    product_category_name::VARCHAR         AS product_category_name,
    product_category_name_english::VARCHAR AS product_category_name_english
FROM read_csv(getvariable('data_path') || '/product_category_name_translation.csv', header = true);


-- ============================================================================
-- 2. CAPA DE PREPARACIÓN (stg_*)
-- ----------------------------------------------------------------------------
-- Una vista por entidad. Cada una declara su grano y aplica solo las
-- decisiones de limpieza que le tocan; nada de lógica de negocio aquí.
-- ============================================================================

-- Grano: una fila por pedido (99.441). Añade las banderas que deciden qué se
-- puede medir en entregas (D3, D4, D5) y el mes de compra para las series (D6).
CREATE OR REPLACE VIEW stg_pedidos AS
SELECT
    order_id,
    customer_id,
    order_status                                        AS estado,
    order_purchase_timestamp                            AS fecha_compra,
    order_approved_at                                   AS fecha_aprobacion,
    order_delivered_carrier_date                        AS fecha_despacho,
    order_delivered_customer_date                       AS fecha_entrega,
    order_estimated_delivery_date                       AS fecha_estimada,
    order_purchase_timestamp::DATE                      AS dia_compra,
    date_trunc('month', order_purchase_timestamp)::DATE AS mes_compra,
    order_status = 'delivered'                          AS es_entregado,
    order_delivered_customer_date IS NOT NULL           AS tiene_fecha_entrega,
    -- Medible = entregado de verdad y con fecha. Son 96.470 de 99.441.
    order_status = 'delivered'
        AND order_delivered_customer_date IS NOT NULL   AS es_medible
FROM raw_orders;

-- Grano: una fila por ítem (112.650). Dinero del pedido vive aquí, no en
-- stg_pedidos: `orders` no tiene columnas de precio (D1).
CREATE OR REPLACE VIEW stg_items AS
SELECT
    order_id,
    order_item_id                                       AS item,
    product_id,
    seller_id,
    shipping_limit_date                                 AS fecha_limite_despacho,
    price                                               AS precio,
    freight_value                                       AS flete,
    price + freight_value                               AS valor_item
FROM raw_order_items;

-- Grano: una fila por pago (103.886). `not_defined` se marca pero no se borra:
-- se excluye solo de los repartos por medio de pago (D11).
CREATE OR REPLACE VIEW stg_pagos AS
SELECT
    order_id,
    payment_sequential                                  AS secuencial,
    payment_type                                        AS tipo_pago,
    payment_type = 'not_defined'                        AS tipo_no_definido,
    payment_installments                                AS cuotas,
    payment_value                                       AS valor_pago
FROM raw_payments;

-- Grano: una fila por review_id tal como viene (99.224). Aquí no se deduplica:
-- el grano de pedido se resuelve en stg_resenas_pedido (D7).
CREATE OR REPLACE VIEW stg_resenas AS
SELECT
    review_id,
    order_id,
    review_score                                        AS nota,
    review_comment_title                                AS titulo,
    review_comment_message                              AS comentario,
    review_creation_date                                AS fecha_creacion,
    review_answer_timestamp                             AS fecha_respuesta
FROM raw_reviews;

-- Grano: una fila por pedido reseñado (98.673), con una sola reseña elegida.
--
-- D7: 789 review_id aparecen más de una vez y ocupan 1.603 filas, y 1.412
-- pedidos tocan alguno de esos ids. La tentación es deduplicar por review_id
-- antes de pasar al grano de pedido, pero eso borra la reseña de 506 pedidos
-- cuya única reseña comparte review_id con otro pedido. Por eso se deduplica
-- DENTRO de cada pedido: si un pedido tiene varias reseñas distintas, se queda
-- la de fecha de creación más reciente.
CREATE OR REPLACE VIEW stg_resenas_pedido AS
SELECT
    order_id,
    review_id,
    nota,
    fecha_creacion,
    fecha_respuesta,
    n_resenas_pedido
FROM (
    SELECT
        order_id,
        review_id,
        nota,
        fecha_creacion,
        fecha_respuesta,
        count(*) OVER (PARTITION BY order_id) AS n_resenas_pedido,
        row_number() OVER (
            PARTITION BY order_id
            ORDER BY fecha_creacion DESC, fecha_respuesta DESC, review_id
        ) AS orden
    FROM stg_resenas
)
WHERE orden = 1;

-- Grano: una fila por customer_id (99.441), que es un pedido, no una persona.
-- La persona es customer_unique_id: 96.096 valores distintos (D2).
CREATE OR REPLACE VIEW stg_clientes AS
SELECT
    customer_id,
    customer_unique_id                                  AS cliente,
    customer_zip_code_prefix                            AS prefijo_postal,
    customer_city                                       AS ciudad,
    customer_state                                      AS estado
FROM raw_customers;

-- Grano: una fila por product_id (32.951). Los 610 productos sin categoría se
-- etiquetan `sin_categoria` en vez de descartarse (D9). Las 2 categorías sin
-- traducción se quedan en portugués.
CREATE OR REPLACE VIEW stg_productos AS
SELECT
    p.product_id,
    p.product_category_name                             AS categoria,
    coalesce(t.product_category_name_english, p.product_category_name) AS categoria_en,
    p.product_category_name IS NULL                     AS sin_categoria,
    p.product_weight_g                                  AS peso_g,
    p.product_length_cm                                 AS largo_cm,
    p.product_height_cm                                 AS alto_cm,
    p.product_width_cm                                  AS ancho_cm,
    p.product_photos_qty                                AS fotos
FROM raw_products p
LEFT JOIN raw_category_translation t
    ON t.product_category_name = p.product_category_name;

-- Grano: una fila por seller_id (3.095)
CREATE OR REPLACE VIEW stg_vendedores AS
SELECT
    seller_id,
    seller_zip_code_prefix                              AS prefijo_postal,
    seller_city                                         AS ciudad,
    seller_state                                        AS estado
FROM raw_sellers;

-- Grano: una fila por categoría traducida (71)
CREATE OR REPLACE VIEW stg_categorias AS
SELECT
    product_category_name                               AS categoria,
    product_category_name_english                       AS categoria_en
FROM raw_category_translation;

-- Grano: una fila por prefijo postal (19.010 de 19.015).
--
-- D10: el origen tiene grano código postal por coordenada (1.000.163 filas).
-- Se agrega a una fila por prefijo con la media de latitud y longitud, y se
-- descartan las 42 filas con coordenadas fuera del rectángulo de Brasil.
-- 5 prefijos solo tenían puntos fuera de Brasil y se quedan sin coordenada;
-- 157 prefijos de clientes (278 filas de `customers`) y 7 de vendedores
-- tampoco aparecen en geolocalización, así que tras el filtro quedan 158
-- prefijos de clientes sin coordenada válida. Solo sirve para mapas y
-- distancias aproximadas: nunca para métricas de entrega.
CREATE OR REPLACE VIEW stg_geolocalizacion AS
SELECT
    geolocation_zip_code_prefix                         AS prefijo_postal,
    avg(geolocation_lat)                                AS latitud,
    avg(geolocation_lng)                                AS longitud,
    count(*)                                            AS puntos,
    any_value(geolocation_state)                        AS estado
FROM raw_geolocation
WHERE geolocation_lat BETWEEN -33.75 AND 5.27
  AND geolocation_lng BETWEEN -73.99 AND -34.79
GROUP BY 1;

-- Grano: una fila por pedido con al menos un ítem (98.666).
-- Agrega los ítems a grano de pedido: cuántas líneas, cuántos vendedores y
-- cuánto dinero. El pedido sin ítems no aparece aquí: se une con LEFT JOIN y
-- queda como dato faltante, no como cero (D8).
CREATE OR REPLACE VIEW stg_pedidos_items AS
WITH agregado AS (
    SELECT
        order_id,
        count(*)                                        AS n_items,
        count(DISTINCT product_id)                      AS n_productos,
        count(DISTINCT seller_id)                       AS n_vendedores,
        sum(precio)                                     AS ingreso,
        sum(flete)                                      AS flete,
        sum(valor_item)                                 AS valor_pedido
    FROM stg_items
    GROUP BY 1
),
principal AS (
    -- Categoría principal = la del ítem más caro del pedido. En empate, la
    -- primera línea. Es una simplificación declarada: un pedido con ítems de
    -- varias categorías se analiza por la que más pesa en dinero.
    SELECT order_id, product_id
    FROM (
        SELECT order_id, product_id,
               row_number() OVER (PARTITION BY order_id ORDER BY precio DESC, item) AS orden
        FROM stg_items
    )
    WHERE orden = 1
)
SELECT a.*, p.product_id AS producto_principal
FROM agregado a
LEFT JOIN principal p USING (order_id);

-- Grano: una fila por pedido con al menos un pago (99.440).
-- D11: los 3 pagos `not_defined` cuentan en el total pero no compiten por ser
-- el medio principal. Lo pagado no es lo facturado (1,04 % de diferencia sobre
-- el total del dataset); se documenta y no se corrige.
CREATE OR REPLACE VIEW stg_pedidos_pagos AS
WITH total AS (
    SELECT order_id,
           sum(valor_pago)                              AS pago_total,
           count(*)                                     AS n_pagos,
           max(cuotas)                                  AS cuotas_max
    FROM stg_pagos
    GROUP BY 1
),
principal AS (
    SELECT order_id, tipo_pago
    FROM (
        SELECT order_id, tipo_pago,
               row_number() OVER (
                   PARTITION BY order_id ORDER BY valor_pago DESC, secuencial
               ) AS orden
        FROM stg_pagos
        WHERE NOT tipo_no_definido
    )
    WHERE orden = 1
)
SELECT t.order_id, t.pago_total, t.n_pagos, t.cuotas_max, p.tipo_pago AS medio_pago_principal
FROM total t
LEFT JOIN principal p USING (order_id);


-- ============================================================================
-- 3. PEDIDOS ENRIQUECIDOS
-- ----------------------------------------------------------------------------
-- Grano: una fila por pedido (99.441). Es la tabla que usan los incrementos 4
-- a 6 y la que hay que mirar antes de escribir cualquier consulta nueva.
-- ============================================================================

CREATE OR REPLACE VIEW stg_orders_enriquecidos AS
SELECT
    -- identidad y geografía del cliente
    p.order_id,
    p.customer_id,
    c.cliente                                           AS customer_unique_id,
    c.ciudad                                            AS ciudad_cliente,
    c.estado                                            AS estado_cliente,
    -- estado y fechas
    p.estado,
    p.fecha_compra,
    p.dia_compra,
    p.mes_compra,
    p.fecha_aprobacion,
    p.fecha_despacho,
    p.fecha_entrega,
    p.fecha_estimada,
    p.es_entregado,
    p.tiene_fecha_entrega,
    p.es_medible,
    -- ítems (nulos cuando el pedido no tiene líneas, D8)
    coalesce(i.n_items, 0)                              AS n_items,
    i.n_productos,
    i.n_vendedores,
    i.ingreso,
    i.flete,
    i.valor_pedido,
    -- categoría del ítem principal (NULL si no hay ítems; `sin_categoria` si
    -- el producto existe pero no tiene categoría, D9)
    CASE WHEN i.n_items IS NULL THEN NULL
         ELSE coalesce(pr.categoria, 'sin_categoria') END AS categoria_principal,
    CASE WHEN i.n_items IS NULL THEN NULL
         ELSE coalesce(pr.categoria_en, 'sin_categoria') END AS categoria_principal_en,
    -- pagos (D11)
    pg.pago_total,
    pg.n_pagos,
    pg.medio_pago_principal,
    pg.cuotas_max,
    -- reseña elegida por pedido (D7)
    r.review_id,
    r.nota                                              AS review_score,
    r.n_resenas_pedido,
    -- tiempo de entrega, en días y sobre DATE (D13)
    date_diff('day', p.dia_compra, p.fecha_entrega::DATE)            AS dias_entrega,
    date_diff('day', p.dia_compra, p.fecha_estimada::DATE)           AS dias_prometidos,
    -- Retraso = entregado − prometido. Negativo = llegó antes de lo prometido.
    date_diff('day', p.fecha_estimada::DATE, p.fecha_entrega::DATE)  AS dias_retraso,
    -- "Tarde" = un día después del día prometido, no de la hora exacta.
    -- Comparar timestamps marcaría como tarde 7.826 pedidos en vez de 6.534.
    (p.es_medible
        AND p.fecha_entrega::DATE > p.fecha_estimada::DATE)          AS entrega_tarde
FROM stg_pedidos p
LEFT JOIN stg_clientes c        ON c.customer_id = p.customer_id
LEFT JOIN stg_pedidos_items i   ON i.order_id = p.order_id
LEFT JOIN stg_productos pr      ON pr.product_id = i.producto_principal
LEFT JOIN stg_pedidos_pagos pg  ON pg.order_id = p.order_id
LEFT JOIN stg_resenas_pedido r  ON r.order_id = p.order_id;


-- ============================================================================
-- 4. VISTAS DE ANÁLISIS (vw_*)
-- ============================================================================

-- Grano: una fila por pedido entregado y con fecha (96.470).
-- Base de todos los análisis de entrega. Deja fuera: 2.965 sin fecha (2.957 de
-- pedidos no entregados + los 8 entregados sin fecha, D3/D5), 1.729 en tránsito,
-- 625 cancelados y 609 no disponibles (D4).
CREATE OR REPLACE VIEW vw_pedidos_entregados AS
SELECT *
FROM stg_orders_enriquecidos
WHERE es_medible;

-- Grano: una fila por pedido entregado comprado entre 2017-01 y 2018-08
-- (96.203). Es la ventana de las series de tiempo (D6): 2016-09, 2016-10,
-- 2016-12, 2018-09 y 2018-10 tienen entre 1 y 324 pedidos, o ninguno.
CREATE OR REPLACE VIEW vw_ventana_analisis AS
SELECT *
FROM vw_pedidos_entregados
WHERE mes_compra BETWEEN DATE '2017-01-01' AND DATE '2018-08-01';

-- Grano: una fila por persona (customer_unique_id, 96.096).
-- Une por la llave correcta (D2). `n_pedidos` cuenta todos los estados;
-- `n_pedidos_entregados` solo los medibles.
CREATE OR REPLACE VIEW vw_clientes AS
SELECT
    e.customer_unique_id                                AS cliente,
    any_value(e.estado_cliente)                         AS estado,
    any_value(e.ciudad_cliente)                         AS ciudad,
    count(*)                                            AS n_pedidos,
    count(*) FILTER (WHERE e.es_medible)                AS n_pedidos_entregados,
    count(*) FILTER (WHERE e.entrega_tarde)             AS n_pedidos_tarde,
    min(e.fecha_compra)                                 AS primera_compra,
    max(e.fecha_compra)                                 AS ultima_compra,
    sum(e.ingreso)                                      AS ingreso_total,
    sum(e.flete)                                        AS flete_total,
    round(avg(e.review_score), 2)                       AS resena_media,
    count(*) > 1                                        AS es_recompra
FROM stg_orders_enriquecidos e
GROUP BY 1;

-- Grano: una fila por llave de cliente (2 filas: customer_id y
-- customer_unique_id). La comparación que justifica D2: con customer_id la
-- recompra da 0 % porque cada customer_id es un pedido.
CREATE OR REPLACE VIEW vw_recompras AS
WITH por_pedido AS (
    SELECT customer_id AS cliente, count(*) AS n_pedidos
    FROM stg_pedidos
    GROUP BY 1
),
por_persona AS (
    SELECT c.cliente, count(*) AS n_pedidos
    FROM stg_pedidos p
    JOIN stg_clientes c USING (customer_id)
    GROUP BY 1
)
SELECT 'customer_id' AS llave,
       count(*) AS clientes,
       count(*) FILTER (WHERE n_pedidos > 1) AS con_mas_de_un_pedido,
       round(100.0 * count(*) FILTER (WHERE n_pedidos > 1) / count(*), 2) AS pct_recompra
FROM por_pedido
UNION ALL
SELECT 'customer_unique_id',
       count(*),
       count(*) FILTER (WHERE n_pedidos > 1),
       round(100.0 * count(*) FILTER (WHERE n_pedidos > 1) / count(*), 2)
FROM por_persona;

-- Grano: una fila (totales globales de los pedidos medibles).
-- Sirve de control rápido y de resumen para el README.
CREATE OR REPLACE VIEW vw_totales AS
SELECT
    count(*)                                            AS pedidos_medibles,
    count(*) FILTER (WHERE entrega_tarde)               AS pedidos_tarde,
    round(100.0 * count(*) FILTER (WHERE entrega_tarde) / count(*), 2) AS pct_tarde,
    sum(ingreso)                                        AS ingreso,
    sum(flete)                                          AS flete,
    round(avg(ingreso), 2)                              AS ticket_promedio,
    round(avg(review_score), 2)                         AS resena_media,
    round(avg(dias_entrega), 2)                         AS dias_entrega_promedio,
    median(dias_entrega)                                AS dias_entrega_mediana,
    round(avg(dias_prometidos), 2)                      AS dias_prometidos_promedio,
    round(avg(dias_retraso), 2)                         AS dias_retraso_promedio
FROM vw_pedidos_entregados;


-- ============================================================================
-- 5. MAPA DE DECISIONES D1–D15
-- ----------------------------------------------------------------------------
-- Cada decisión del notebook 02, con dónde se aplica en esta capa.
--
-- D1  Grano. Pedidos a nivel de order_id (stg_pedidos, stg_orders_enriquecidos);
--     ingresos y flete a nivel de ítem (stg_items, stg_pedidos_items). Ninguna
--     vista suma price desde orders: esa columna no existe ahí. APLICADA.
--
-- D2  Identidad del cliente. stg_clientes.cliente = customer_unique_id;
--     stg_orders_enriquecidos y vw_clientes se agrupan por esa llave.
--     vw_recompras deja la comparación con customer_id a la vista: 2.997 de
--     96.096 (3,12 %) contra 0 de 99.441. APLICADA.
--
-- D3  Pedidos sin fecha de entrega (2.965, 2,98 %). stg_pedidos los marca con
--     tiene_fecha_entrega = false; vw_pedidos_entregados los excluye; siguen
--     contados en stg_pedidos y en stg_orders_enriquecidos. Nunca se imputa
--     una fecha. APLICADA.
--
-- D4  Estados no entregados (1.729 en shipped/invoiced/processing/created/
--     approved, 625 cancelados, 609 no disponibles). es_medible = false; se
--     conservan con su estado para analizarlos aparte. APLICADA.
--
-- D5  Los 8 pedidos "delivered" sin fecha. es_medible = false y quedan
--     reportados como inconsistencia del origen; no se corrigen a mano.
--     APLICADA.
--
-- D6  Ventana temporal 2017-01 a 2018-08. vw_ventana_analisis (96.203
--     pedidos). Los totales globales usan todas las filas. APLICADA.
--
-- D7  Reseñas duplicadas. stg_resenas conserva el grano de review_id;
--     stg_resenas_pedido deduplica dentro de cada pedido, no globalmente
--     (hacerlo global borraría la reseña de 506 pedidos). APLICADA.
--
-- D8  Pedidos sin líneas (775). LEFT JOIN en stg_orders_enriquecidos: n_items
--     queda en 0 y el dinero en NULL (dato faltante, no cero). El pedido sin
--     pago (1) también queda NULL en pago_total. APLICADA.
--
-- D9  Categorías. stg_productos etiqueta `sin_categoria` los 610 productos sin
--     categoría y mantiene en portugués las 2 sin traducción (pc_gamer y
--     portateis_cozinha_e_preparadores_de_alimentos). La categoría principal
--     del pedido es la del ítem más caro: simplificación declarada. APLICADA.
--
-- D10 Geolocalización. stg_geolocalizacion agrega a una fila por prefijo
--     (19.010 de 19.015), descarta las 42 filas fuera de Brasil y pierde los
--     5 prefijos que solo tenían puntos fuera. Solo para mapas y distancias
--     aproximadas; ninguna métrica de entrega depende de ella. APLICADA.
--
-- D11 Pagos. Los 3 pagos `not_defined` cuentan en el total pero no compiten por
--     el medio principal. Lo pagado contra lo facturado: 16.008.872,12 contra
--     15.843.553,24 BRL en todo el dataset, 165.318,88 de diferencia (1,04 %).
--     Se documenta y no se corrige. APLICADA.
--
-- D12 Dinero en BRL corrientes, DECIMAL(12,2), sin ajuste por inflación.
--     Las comparaciones entre años van por porcentajes o ticket promedio.
--     APLICADA.
--
-- D13 Fechas sin zona horaria; duraciones en días sobre DATE. APLICADA.
--
-- D14 Nombres de columna del origen conservados (product_name_lenght,
--     product_description_lenght). APLICADA.
--
-- D15 Outliers. No se elimina ningún precio ni flete: los extremos observados
--     (0,85 a 6.735 BRL en precio; 0 a 409,68 BRL en flete) se quedan. Los
--     pedidos con flete cero se revisan en el incremento de flete.
--     DIFERIDA al incremento 6, a propósito.
--
-- Resumen: D1–D14 aplicadas; D15 diferida con razón.
-- ============================================================================
