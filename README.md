# Análisis de e-commerce Olist (Brasil, 2016–2018)

Análisis de 99.441 pedidos reales de Olist, el mayor marketplace de Brasil, con una
pregunta concreta: **¿qué hace que un pedido llegue tarde y cuánto le cuesta a la
empresa en satisfacción del cliente?**

Proyecto de portafolio de análisis de datos. Estado: en construcción (incrementos 1 a 3
completados).

## La pregunta de negocio

Olist vende a través de miles de vendedores independientes y entrega con
transportadoras terceras. Cuando el pedido llega, el cliente recibe una encuesta de
satisfacción de 1 a 5 estrellas. La empresa controla el plazo estimado que le promete
al cliente, pero no controla directamente ni el despacho del vendedor ni la ruta de la
transportadora.

Pregunta principal: **¿qué factores del pedido predicen una entrega tardía y cuánto
baja la calificación del cliente cuando la entrega se retrasa?**

Sub-preguntas que estructuran el análisis:

1. ¿Qué porcentaje de pedidos llega después de la fecha estimada, y cómo varía por
   estado, por mes y por categoría de producto?
2. ¿Cuánto baja la reseña de un pedido tarde frente a uno a tiempo?
3. ¿El retraso nace en el vendedor (despacho) o en el transporte (entrega)?
4. ¿El flete alto se relaciona con más retraso, y con peor calificación?

## Los datos

- **Fuente:** [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce),
  Kaggle, versión 9 (publicada el 2021-10-01).
- **Contenido:** 9 archivos CSV con 99.441 pedidos entre septiembre de 2016 y octubre de
  2018, más catálogo de productos, vendedores, pagos, reseñas y geolocalización por
  código postal.
- **Licencia:** CC BY-NC-SA 4.0. Uso no comercial, con atribución y compartiendo igual.
- **Atribución:** datos publicados por Olist en Kaggle (curador: Francisco Magioli).
- **Anonimización:** Olist reemplazó los nombres de tiendas y socios por casas de Juego
  de Tronos en los textos de reseñas. No hay datos personales de clientes.
- **Los CSV no viven en este repositorio.** `data/` está en `.gitignore`; se descargan
  de la fuente original (ver abajo).

## Estructura del repositorio

```
.
├── README.md
├── requirements.txt              # entorno completo con versiones fijas
├── data/                         # los 9 CSV de Kaggle (ignorado por git)
├── sql/
│   └── staging.sql               # capa limpia: vistas tipadas, de preparación y de análisis
└── notebooks/
    ├── 01_exploracion_olist.ipynb    # primer contacto: vistas DuckDB y conteo general
    ├── 02_auditoria_datos.ipynb      # auditoría: grano, nulos, llaves, decisiones de limpieza
    └── 03_capa_limpia.ipynb          # ejecuta el SQL y verifica las cifras contra la auditoría
```

## Cómo reproducirlo

### 1. Clonar e instalar

```bash
git clone https://github.com/alejoramiga/olist-ecommerce-analysis.git
cd olist-ecommerce-analysis
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
```

Mínimo necesario: `duckdb`, `pandas`, `matplotlib`, `jupyterlab`. `requirements.txt` es el
volcado completo del entorno donde se generaron los notebooks, con versiones fijas;
incluye herramientas de desarrollo que se pueden recortar.

### 2. Descargar los datos

Opción A, con la CLI de Kaggle (requiere el token en `~/.kaggle/kaggle.json`):

```bash
pip install kaggle
kaggle datasets download -d olistbr/brazilian-ecommerce -p data --unzip
```

Opción B, manual: entrar a
<https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce>, botón **Download**, y
descomprimir el contenido dentro de `data/`.

Al terminar, `data/` debe tener exactamente estos 9 archivos:

```
data/
├── olist_customers_dataset.csv
├── olist_geolocation_dataset.csv
├── olist_order_items_dataset.csv
├── olist_order_payments_dataset.csv
├── olist_order_reviews_dataset.csv
├── olist_orders_dataset.csv
├── olist_products_dataset.csv
├── olist_sellers_dataset.csv
└── product_category_name_translation.csv
```

El notebook 02 falla con un mensaje explícito si falta alguno, así que sirve como
verificación de la descarga.

### 3. Ejecutar

```bash
jupyter lab
```

Abrir los notebooks en orden. No hay paso de carga ni de conversión: se leen los CSV
directamente con DuckDB (`read_csv`) desde `../data`, así que basta con abrir el
notebook desde la carpeta `notebooks/`.

El notebook 03 ejecuta `sql/staging.sql`. El mismo archivo se puede correr directo en
DuckDB, sin Python de por medio:

```sql
SET VARIABLE data_path = 'data';
.read sql/staging.sql
```

## Qué hace cada notebook

| Notebook | Contenido | Estado |
|---|---|---|
| `01_exploracion_olist` | Primer contacto: crea vistas DuckDB sobre tres tablas y cuenta pedidos totales, rango de fechas y pedidos sin fecha de entrega. | listo |
| `02_auditoria_datos` | Auditoría de las 9 tablas: recuentos contra las cifras publicadas, rangos de fechas, nulos y duplicados por columna, grano y llaves, desglose de los 2.965 pedidos sin fecha de entrega, y decisiones de limpieza escritas. | listo |
| `03_capa_limpia` | Ejecuta `sql/staging.sql`: vistas crudas tipadas, vistas de preparación con grano declarado, pedidos enriquecidos y vistas de análisis. Comprueba 53 cifras contra la auditoría y deja la recompra medida con las dos llaves de cliente. | listo |

## Resultados

Cifras de la capa limpia sobre los 96.470 pedidos entregados y con fecha de entrega, de
los 99.441 totales. Quedan fuera los 2.965 pedidos sin fecha (2.957 que por su estado no
se habían entregado y 8 marcados como entregados sin fecha), los 1.729 en tránsito, los
625 cancelados y los 609 no disponibles.

| Métrica | Valor |
|---|---|
| Pedidos medibles | 96.470 de 99.441 |
| Entregas tardías | 6.534 (6,77 %) |
| Días de entrega, mediana | 10 |
| Días de entrega, promedio | 12,50 |
| Días prometidos, promedio | 24,37 |
| Ingreso (BRL) | 13.220.248,93 |
| Flete (BRL) | 2.198.145,90 |
| Ticket promedio (BRL) | 137,04 |
| Reseña media | 4,16 |
| Recompra por `customer_unique_id` | 3,12 % (2.997 de 96.096) |
| Recompra por `customer_id` | 0 % |

**Cómo se mide "tarde":** un pedido cuenta como tardío cuando la fecha de entrega es
posterior al día prometido, no cuando supera la hora exacta. La fecha estimada viene a
medianoche, así que comparar timestamps marcaría como tarde cualquier entrega de ese
mismo día: 7.826 pedidos en lugar de 6.534.

| # | Incremento | Estado |
|---|---|---|
| 1 | README con la pregunta, la fuente y la reproducción | hecho |
| 2 | Auditoría de datos (notebook 02) | hecho |
| 3 | Capa limpia en SQL: grano, llaves y tabla de pedidos enriquecida | hecho |
| 4 | Entregas tardías por estado, mes y categoría | pendiente |
| 5 | Retraso frente a satisfacción: reseñas de pedidos tarde contra a tiempo | pendiente |
| 6 | Flete, vendedores y cierre con cinco hallazgos | pendiente |

## Decisiones de limpieza

Están escritas al final del notebook 02, cada una con el número que la justifica. Las
que más afectan cualquier análisis posterior:

- **Grano:** los pedidos se analizan a nivel de `order_id`; los ingresos y el flete se
  suman a nivel de ítem (`order_items`). Sumar `price` desde `orders` no es posible
  porque esa columna no existe ahí.
- **Cliente:** se identifica por `customer_unique_id`. `customer_id` es único por pedido,
  así que unir por él deja la recompra en 0 % (verificado: 0 clientes con más de un
  pedido, contra 2.997 con `customer_unique_id`).
- **Ventana temporal:** las series de tiempo usan 2017-01 a 2018-08. Los meses de 2016 y
  los de septiembre y octubre de 2018 tienen entre 1 y 324 pedidos, o ninguno, y
  distorsionan cualquier tendencia.
- **Fechas de entrega faltantes:** 2.965 pedidos (2,98 %) no tienen fecha de entrega. Se
  excluyen de las métricas de tiempo y de retraso, y se conservan en los conteos por
  estado.

## Advertencias sobre los datos

- Las fechas vienen sin zona horaria, en hora local de Brasil.
- `price` y `freight_value` están en reales (BRL) corrientes, sin ajuste por inflación.
- Hay reseñas duplicadas por `review_id` y dos nombres de columna con un error de origen
  (`product_name_lenght`, `product_description_lenght`). Se documentan en el notebook 02.

## Licencia

- **Datos:** CC BY-NC-SA 4.0, de Olist vía Kaggle. Cualquier uso debe citar la fuente y
  respetar la cláusula no comercial.
- **Código:** pendiente de definir.
