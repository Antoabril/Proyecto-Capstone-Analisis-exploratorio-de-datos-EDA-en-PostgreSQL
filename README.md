# Proyecto-Capstone-An-lisis-exploratorio-de-datos-EDA-en-PostgreSQL
Proyecto final

Tenemos la base de datos de una tienda que quiere obtener cierta información de sus ventas, productos y clientes.
En principio, podemos observar que la bdd es solida.Reúne la información de los años 2024, 2025 y 2026 (Hasta el mes de Octubre). 
Tenemos 2522 pedidos completados, lo que representa el 84% de los pedidos, y nos puede dar un gran panorama. Y un total de 128 clientes activos, de los cuales hay 42 que su ultima compra fue hace mas de 6 meses y hay una cantidad de 30 clientes que nunca compraron.

Pudimos determinar que el año de mejor facturación fue el año 2025, con una facturación anual del $579.771.150 y un promedio mensual de $48.314.262,50.
Esto nos indica que se debe reforzar el plan de ventas del año 2026 y próximo año 2027, para poder mantener y mejorar la facturación corriente.

De la facturación histórica pudimos hallar los 5 clientes que mas compras realizaron, lo bueno de este análisis es que encontramos que estos clientes representan el 5% de la facturación por lo que la empresa no depende de solo un puñado de activos.

De las categorías de productos pudimos obtener los siguientes datos:

productos de almacenamiento:
Su mayor compradora fue: Florencia Diaz (id 16).
El producto que lidero esta categoría fue: Disco externo 2GB.
Tuvo los productos con la menor rotación y estos fueron: Disco SSD 1TB, Pnedrive 128 GB y Tarjeta micro SD 256GB.

audio: 
Su mayor comprador fue: Luis Ruiz (id 21).
El producto que lidero esta categoría fue: Microfono USB.

computación:
Su mayor compradora fue: Camila Torres (id 70).
El producto que lidero esta categoría fue: Notebook 14".
Es la categoría que lidera las ventas web.

periféricos: 
Su mayor compradora fue: Paula Alvarez (id 38).
El producto que lidero esta categoría fue: Teclado mecánico.

redes: 
Su mayor compradora fue: Marta Benitez (id 122).
El producto que lidero esta categoría fue: Router Wifi 6.

telefonía:
Su mayor compradora fue: Sofia Acosta.(id 124).
El producto que lidero esta categoría fue: Smartphone de gama alta.


Del análisis de pedidos, pudimos determinar que los 10 clientes que realizaron su compra en un periodo mayor a 6 meses atrás, son clientes del Sur Argentino y no son clientes destacados de nuestro historial. Por lo tanto, se recomienda compartir a estos clientes promociones o descuentos para que reactiven su conexión con la empresa.
Se podría ofrecer envios gratis a Bariloche o la ciudad de Cipolletti para incentivar su participación.

Por ultimo, pudimos separar la facturación en tres categorías.
En el año 2026 cada una representa: 
El segmento gold es el que mas facturación genera, siendo un 48% de la facturación anual,
Segmento Silver representa un 33% 
Segmento bronze un 19%.


Esto nos da una idea de que podríamos llegar a clasificar a nuestros clientes según categorías, y ofrecer promociones o descuentos. Para incentivar la compra de aquellos que no tienen tanta presencia en la facturación y para mantener a los clientes que son importantes.

