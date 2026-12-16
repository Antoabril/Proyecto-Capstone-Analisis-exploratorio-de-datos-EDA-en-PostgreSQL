/* =====================================================================
   PROYECTO FINAL (CAPSTONE) - SQL / PostgreSQL
   Archivo : analisis.sql
   Base    : capstone_project  (ejecutar antes estructura.sql)
   Autor   : Antonella Menendez  |  Comisión: #93630

   PROBLEMA DE NEGOCIO
   La dirección de la tienda online quiere saber: (1) quiénes son sus
   mejores clientes, (2) cómo evolucionan las ventas mes a mes, (3) qué
   productos no rotan, (4) qué se vende mejor en cada categoría y
   (5) a qué clientes estamos perdiendo.

   REGLAS DE NEGOCIO (decisiones explícitas sobre los datos)
   - Solo cuentan pedidos 'completado': los cancelados/pendientes no
     generaron ingreso e inflarían los totales.
   - Fecha de corte del análisis: 2026-10-31 (último día con datos). Se
     usa una fecha fija y no CURRENT_DATE para que los resultados sean
     reproducibles.
   - Moneda: pesos argentinos (ARS).
   ===================================================================== */

/* =====================================================================
   PASO 0 - AUDITORÍA DE CALIDAD (antes de analizar, mirar los datos)
   ===================================================================== */

/* 0.1 Tipos de datos: confirmamos que fechas sean DATE y montos NUMERIC,
   porque sumar/ordenar texto o floats daría resultados incorrectos.
   Nota: en estructura.sql ya están definidos como DATE y NUMERIC(10,2);
   estas sentencias aseguran el tipo correcto si vinieran de otro origen. */

ALTER TABLE pedidos
    ALTER COLUMN fecha_pedido TYPE DATE;

ALTER TABLE clientes
    ALTER COLUMN fecha_alta TYPE DATE;

ALTER TABLE productos
    ALTER COLUMN precio_lista TYPE NUMERIC(10,2);

ALTER TABLE pedidos
    ALTER COLUMN precio_unitario TYPE NUMERIC(10,2);

/* 0.2 Nulos en columnas críticas. COUNT(*) - COUNT(col) cuenta los NULL
   porque COUNT(col) ignora los desconocidos.
   Así sabremos en cuántos registros no tenemos la información completa. */

SELECT COUNT(fecha_pedido) AS total_pedidos_con_fecha FROM pedidos;
SELECT COUNT(*) - COUNT(fecha_pedido) AS pedidos_fecha_nula FROM pedidos;
SELECT COUNT(precio_unitario) AS total_pedidos_con_precio FROM pedidos;
SELECT COUNT(*) - COUNT(precio_unitario) AS precio_unitario_nulo FROM pedidos;
SELECT COUNT(*) - COUNT(descuento) AS descuento_nulo FROM pedidos;

/*la cantidad de valores nulos de ambas columnas es menor al 5% de los datos cargados
 en cada una de ellas. Por lo tanto la bdd es representativa para el caso que queremos analizar
 y no tendremos información cesgada por la falta de estos datos. */

-- 0.3 Distribución por estado: justifica el filtro 'completado'de las reglas de negocio.
/*PRIMERO EVALUAMOS LA CANTIDAD DE PEDIDOS Y QUE CANTIDAD ESTA EN DIFERENTES ESTADOS */

SELECT COUNT(*) AS total_pedidos FROM PEDIDOS;
SELECT
    estado,
    COUNT(*) AS cantidad_pedidos,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS porcentaje
FROM PEDIDOS
GROUP BY estado
ORDER BY cantidad_pedidos DESC;

--Tenemos 2522 pedidos completados, lo que representa el 84% de los pedidos.

/* =====================================================================
   PASO 1 - LIMPIEZA Y TRANSFORMACIÓN (capa limpia reutilizable)
   Se crea una vista para aplicar las reglas UNA sola vez y no repetir
   COALESCE en cada consulta (menos errores y código más legible).
   ===================================================================== */

CREATE OR REPLACE VIEW v_ventas_limpias AS
SELECT
    p.pedido_id,
    p.cliente_id,
    p.producto_id,
    pr.nombre AS producto_nombre,
    pr.categoria,
    p.fecha_pedido,
    p.cantidad,
    COALESCE(p.precio_unitario, pr.precio_lista) AS precio_unitario_limpio,
    COALESCE(p.descuento, 0) AS descuento_limpio,
    ROUND(
        p.cantidad
        * COALESCE(p.precio_unitario, pr.precio_lista)
        * (1 - COALESCE(p.descuento, 0)),
        2
    ) AS subtotal,
    p.estado,
    p.canal
FROM pedidos p
JOIN productos pr ON p.producto_id = pr.producto_id
WHERE p.estado = 'completado'AND p.fecha_pedido IS NOT NULL;

/* En esta consulta, si falta el precio unitario por error de carga, recuperamos el precio de lista del producto.
Si el descuento es NULL, lo tratamos como 0 para que no rompa los calculos. Y calculamos el monto neto de la linea de compra.*/

/* =====================================================================
   CONSULTA 1 - TOP 5 CLIENTES POR GASTO TOTAL  (JOIN + GROUP BY + SUM)
   Pregunta: ¿quiénes concentran más facturación?
   ===================================================================== */

-- Agrupamos por cliente_id (clave única) y no por nombre: hay clientes
-- homónimos y agrupar por nombre los fusionaría por error.
-- Complemento: ¿cuánto pesan los 5 mejores sobre la facturación total?
-- Sirve para medir el riesgo de depender de pocos clientes.

WITH facturacion_metricas AS (
    SELECT
        cliente_id,
        SUM(subtotal) AS facturacion_total
    FROM v_ventas_limpias
    GROUP BY cliente_id
)
SELECT
    c.cliente_id,
    c.nombre,
    f.facturacion_total,
    SUM(f.facturacion_total) OVER () AS facturacion_empresa,
    ROUND(100.0 * f.facturacion_total / SUM(f.facturacion_total) OVER (), 2) AS p_facturacion
FROM facturacion_metricas f
JOIN clientes c ON c.cliente_id = f.cliente_id
ORDER BY f.facturacion_total DESC
LIMIT 5;

/*con esta consulta obtenemos el id de los 5 clientes que mas facturación generaron con sus compras.
 * Con el número de ID traemos el nombre del mismo, con la sumatoria de los pedidos COMPLETADOS, con sus
 * correspondientes descuentos según el producto comprado, pude detectar que porcentaje de la facturación
 * total representa cada uno de ellos.
 * El mejor cliente representa 1,31% de la facturación.
 * Los 5 mejores clientes representan un 5% de la facturación de la empresa.
 * No se depende de pocos clientes ya que son valores pequeños, PERO en la cartera de clientes actual
 * representan una gran cantidad de compras estas 5 personas.
 */

/* =====================================================================
   CONSULTA 2 - VENTAS TOTALES POR MES  (funciones de fecha + LAG)
   Pregunta: ¿hay tendencia o estacionalidad?
   ===================================================================== */

-- Normalizo las fechas al primer día de cada mes con DATE_TRUNC y uso LAG() para comparar cada mes contra el mes inmediatamente anterior.

WITH ventas_mensuales AS (
    SELECT
        DATE_TRUNC('month', fecha_pedido)::DATE AS mes,
        COUNT(*) AS cantidad_lineas,
        SUM(subtotal) AS ventas_mes
    FROM v_ventas_limpias
    GROUP BY DATE_TRUNC('month', fecha_pedido)
)
SELECT
    mes,
    cantidad_lineas,
    ventas_mes,
    LAG(ventas_mes) OVER (ORDER BY mes) AS ventas_mes_anterior,
    ROUND(
        100.0 * (ventas_mes - LAG(ventas_mes) OVER (ORDER BY mes))
        / NULLIF(LAG(ventas_mes) OVER (ORDER BY mes), 0),
        2
    ) AS variacion_pct
FROM ventas_mensuales
ORDER BY mes;

-- Ventas por año con EXTRACT: como el cierre de 2026 tiene solo 10 meses,se compara también el promedio mensual para no sacar una
--conclusión falsa de "2026 vendió menos".

SELECT
    EXTRACT(YEAR FROM fecha_pedido)::INTEGER AS anio,
    COUNT(DISTINCT DATE_TRUNC('month', fecha_pedido)) AS meses_con_datos,
    SUM(subtotal) AS facturacion_anual,
    ROUND(
        SUM(subtotal) / COUNT(DISTINCT DATE_TRUNC('month', fecha_pedido)),
        2
    ) AS promedio_mensual
FROM v_ventas_limpias
GROUP BY EXTRACT(YEAR FROM fecha_pedido)
ORDER BY anio;

/* Vemos que en el año 2025  se tuvo la mayor facturación anual y el mayor promedio mensual.
 * Si bien el 2026 tiene solo 10 meses, por el promedio mensual que se tiene no vemos que llegue a 
 * superar o igualar al año previo. */

/* =====================================================================
   CONSULTA 3 - 3 PRODUCTOS MENOS VENDIDOS
   Pregunta: ¿qué productos no rotan y ocupan espacio/capital?
   ===================================================================== */

-- Partimos de productos con LEFT JOIN: un producto con CERO ventas no va a aparece en v_ventas_limpias, y con un JOIN normal quedaría fuera
--del ranking justo siendo el "menos vendido".

SELECT
    pr.producto_id,
    pr.nombre,
    pr.categoria,
    COALESCE(SUM(v.cantidad), 0) AS unidades_vendidas,
    COALESCE(SUM(v.subtotal), 0) AS ingreso_total
FROM productos pr
LEFT JOIN v_ventas_limpias v ON pr.producto_id = v.producto_id
GROUP BY pr.producto_id, pr.nombre, pr.categoria
ORDER BY unidades_vendidas ASC, ingreso_total ASC
LIMIT 3;

/* Los productos con menor rotacion son: Disco SSD 1TB, Pendrive 128GB y Tarjeta micro SD 256GB.
 * La sumatoria de los ingresos de estos tres productos no iguala al promedio mensual de ventas, es
 * la 3era parte. Por lo tanto, se podria evaluar un descuento o plan de ventas para que esten 
 * mas presente en la facturacion.*/

/* =====================================================================
   CONSULTA 4 - RANKING POR CATEGORÍA CON RANK()  (Window Function)
   Pregunta: dentro de cada categoría, ¿qué productos lideran?
   ===================================================================== */

-- PARTITION BY categoria reinicia el ranking en cada categoría.
-- Se usa RANK() (y no ROW_NUMBER) para que dos productos con el mismo ingreso compartan posición en lugar de desempatar arbitrariamente.

WITH ventas_producto AS (
    SELECT
        categoria,
        producto_nombre,
        SUM(cantidad) AS unidades_vendidas,
        SUM(subtotal) AS ingreso_total
    FROM v_ventas_limpias
    GROUP BY categoria, producto_nombre
)
SELECT
    categoria,
    producto_nombre,
    unidades_vendidas,
    ingreso_total,
    RANK() OVER (PARTITION BY categoria ORDER BY ingreso_total DESC) AS ranking_categoria
FROM ventas_producto
ORDER BY categoria, ranking_categoria;

/* Los productos que lideran las categorias son: Disco externo 2GB, Microfono USB, Notebook 14",
 * Teclado mecanico, Router Wifi 6, Smartphone de gama alta,
 */

/* Variante: ranking de CLIENTES por categoría según lo que compraron(los 2 mejores de cada una). 
 * Se agrega por cliente antes de rankear: las líneas individuales tienen precios de lista iguales y 
 * generarían empates masivos en el puesto 1 (ranking sin valor analítico). */

WITH gasto_cliente_categoria AS (
    SELECT
        v.categoria,
        c.cliente_id,
        c.nombre AS cliente_nombre,
        SUM(v.subtotal) AS gasto_total
    FROM v_ventas_limpias v
    JOIN clientes c ON v.cliente_id = c.cliente_id
    GROUP BY v.categoria, c.cliente_id, c.nombre
),
ranking_clientes AS (
    SELECT
        categoria,
        cliente_id,
        cliente_nombre,
        gasto_total,
        RANK() OVER (PARTITION BY categoria ORDER BY gasto_total DESC) AS puesto
    FROM gasto_cliente_categoria
)
SELECT
    categoria,
    puesto,
    cliente_id,
    cliente_nombre,
    gasto_total
FROM ranking_clientes
WHERE puesto <= 2
ORDER BY categoria, puesto;
/* La mayor compradora de productos de almacenamiento fue Florencia Diaz (id 16), el mayor comprador de audio
 * fue Luis Ruiz (id 21), la mayor compradora de computacion fue Camila Torres (id 70), de perifericos fue Paula Alvarez (id 38),
 * de redes Marta Benitez (id 122) y de telefonia fue Sofia Acosta.(id 124) */

/* =====================================================================
   CONSULTA 5 - ANÁLISIS DE CHURN (BAJAS)  (LEFT JOIN + IS NULL)
   Pregunta: ¿a qué clientes estamos perdiendo?
   Definición: cliente sin compras completadas en los 6 meses previos a
   la fecha de corte (2026-10-31), o que nunca compró.
   ===================================================================== */

-- LEFT JOIN con la condición de fecha DENTRO del ON (no en el WHERE):
-- si la pusiéramos en el WHERE, el LEFT JOIN se comportaría como INNER
-- y los clientes sin compras recientes desaparecerían del resultado.

SELECT
    c.cliente_id,
    c.nombre,
    c.email,
    c.ciudad,
    MAX(vh.fecha_pedido) AS ultima_compra_historica,
    CASE
        WHEN MAX(vh.fecha_pedido) IS NULL THEN 'Nunca compró'
        ELSE 'Churn reciente (> 6 meses sin comprar)'
    END AS motivo_baja
FROM clientes c
LEFT JOIN v_ventas_limpias vr
    ON c.cliente_id = vr.cliente_id
   AND vr.fecha_pedido > DATE '2026-10-31' - INTERVAL '6 months'
   AND vr.fecha_pedido <= DATE '2026-10-31'
LEFT JOIN v_ventas_limpias vh
    ON c.cliente_id = vh.cliente_id
WHERE vr.pedido_id IS NULL
GROUP BY c.cliente_id, c.nombre, c.email, c.ciudad
ORDER BY ultima_compra_historica NULLS LAST, c.cliente_id;

-- Resumen para el informe: churn reciente vs. clientes que nunca compraron.

WITH estado_clientes AS (
    SELECT
        c.cliente_id,
        MAX(vh.fecha_pedido) AS ultima_compra,
        COUNT(vr.pedido_id) AS compras_ultimos_6m
    FROM clientes c
    LEFT JOIN v_ventas_limpias vr
        ON c.cliente_id = vr.cliente_id
       AND vr.fecha_pedido > DATE '2026-10-31' - INTERVAL '6 months'
       AND vr.fecha_pedido <= DATE '2026-10-31'
    LEFT JOIN v_ventas_limpias vh
        ON c.cliente_id = vh.cliente_id
    GROUP BY c.cliente_id
)
SELECT
    CASE
        WHEN ultima_compra IS NULL THEN 'Nunca compró'
        WHEN compras_ultimos_6m = 0 THEN 'Churn reciente (> 6 meses)'
        ELSE 'Activo'
    END AS estado_cliente,
    COUNT(*) AS cantidad_clientes
FROM estado_clientes
GROUP BY estado_cliente
ORDER BY cantidad_clientes DESC;

/* Tenemos 128 clientes activos, de los cuales hay 42 que su ultima compra fue hace mas de 6 meses
 * y hay una cantidad de 30 que nunca compraron.
 * En el analisis podemos ver que los 10 clientes que realizaron su ultima compra en 2025 o 
 * inicios del 2026 son del Sur Argentino.
 * Lo que podemos apreciar es que ninguno de estos clientes estan dentro de los mejores clientes de cada
 * categoria de producto. Por lo tanto, no estamos perdiendo clientes que representen gran parte
 * de la facturacion. */

/* =====================================================================
   CONSULTA 6 - SEGMENTACIÓN GOLD / SILVER / BRONZE Y COMPRA ANUAL
   Pregunta: ¿cómo se reparte la base de clientes por valor y cuánto
   gasta en promedio cada segmento por año?
   ===================================================================== */

-- Usamos NTILE(3) sobre el gasto histórico de cada cliente para dividir en 3 partes iguales (1 = Gold, 2 = Silver, 3 = Bronze).

WITH gasto_por_cliente AS (
    SELECT
      cliente_id,
      SUM(subtotal) AS gasto_historico
    FROM v_ventas_limpias
    GROUP BY cliente_id
),
segmentacion AS (
    SELECT
        cliente_id,
        gasto_historico,
        CASE NTILE(3) OVER (ORDER BY gasto_historico DESC)
         WHEN 1 THEN 'Gold'
         WHEN 2 THEN 'Silver'
         ELSE 'Bronze'
         END AS segmento
         FROM gasto_por_cliente
)
SELECT
    EXTRACT(YEAR FROM v.fecha_pedido)::INTEGER AS anio,
    s.segmento,
    COUNT(DISTINCT v.cliente_id) AS clientes_activos,
    SUM(v.subtotal) AS facturacion_segmento,
    ROUND(SUM(v.subtotal) / COUNT(DISTINCT v.cliente_id), 2) AS promedio_anual_por_cliente
FROM v_ventas_limpias v
JOIN segmentacion s ON v.cliente_id = s.cliente_id
GROUP BY EXTRACT(YEAR FROM v.fecha_pedido), s.segmento
ORDER BY anio,
CASE s.segmento WHEN 'Gold' THEN 1 WHEN 'Silver' THEN 2 ELSE 3 END;

/*Podemos ver que en el año 2026,se tuvo en promedio 54 clientes activos en cada segmento.
 * El segmento gold es el que mas facturacion genera,siendo un 48% de la facturacion anual,
 * el segmento Silver representa un 33% y el segmento bronze un 19%.
 */

/* =====================================================================
   EXTRA A - WHERE vs HAVING
   WHERE filtra filas ANTES de agrupar; HAVING filtra grupos DESPUÉS.
   ===================================================================== */

-- Categorías con más de 1 millón en ventas del canal 'web'.
-- 'canal' se filtra con WHERE (dato de cada fila, reduce el trabajo del
-- GROUP BY) y el monto acumulado con HAVING (solo existe tras agregar).

SELECT
    categoria,
    COUNT(*) AS cantidad_lineas,
    SUM(subtotal) AS total_ventas_web
FROM v_ventas_limpias
WHERE canal = 'web'
GROUP BY categoria
HAVING SUM(subtotal) > 1000000
ORDER BY total_ventas_web DESC;

/*Tenemos una gran cantidad de ventas de la categoria computacion por la web,
 * lo cual nos sirve como informacion para lanzar descuentos de otras categorias que
 * aliente a aumentar sus ventas a traves de la web*/
 */

/* =====================================================================
   EXTRA B - OPTIMIZACIÓN: EXPLAIN ANALYZE
   Se compara el plan con y sin índice sobre pedidos.cliente_id para ver
   cómo pasa de Seq Scan (lee toda la tabla) a Index/Bitmap Scan.
   ===================================================================== */

-- Con el índice idx_pedidos_cliente creado en estructura.sql
EXPLAIN ANALYZE
SELECT *
FROM pedidos
WHERE cliente_id = 42;

-- Lo quitamos para comparar, y lo recreamos para dejar la base como estaba.

DROP INDEX IF EXISTS idx_pedidos_cliente;
EXPLAIN ANALYZE
SELECT *
FROM pedidos
WHERE cliente_id = 42;

CREATE INDEX idx_pedidos_cliente ON pedidos (cliente_id);
