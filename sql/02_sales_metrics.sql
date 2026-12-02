/* =====================================================================
   02_sales_metrics.sql

   目的
   分析 Olist 电商数据集的销售表现、商品品类表现及订单金额分布。

   分析范围
   涉及数据表：orders、order_items、products、product_category_name
   1. 销售趋势：月度订单量、GMV、客单价、环比增长及同比增长
   2. 品类分析：品类 GMV、品类订单数、GMV 占比、累计 GMV 占比及 Top 10 品类
   3. 订单金额分布：整体订单 GMV 中位数及月度订单 GMV 中位数

   统一业务口径
   - GMV = price + freight_value
   - 有效订单：排除 order_status 为 canceled、unavailable 的订单
   - 分析时间范围：2017-01 至 2018-08（含首尾月份）
   - 销售指标仅统计存在 order_items 明细的订单
   - AOV = 总 GMV / 去重订单数
   - 第 2.3 节的 category_aov 定义为品类 GMV / 包含该品类的去重订单数；
     一笔订单可能包含多个品类，因此该指标不等同于整笔订单的客单价。

   文件说明
   本文件仅保留最终分析与验证查询；
   一次性探索查询统一存放在 scratch.sql。
   ===================================================================== */


/* =====================================================================
   1. 销售分析
   ===================================================================== */


/* ---------------------------------------------------------------------
   1.1 月度订单量

   统计符合条件且存在商品明细的去重订单数。
   时间范围：2017-01 至 2018-08，共 20 个连续月份。
   2016 年数据较稀疏且不完整；2018-08 之后的数据不纳入分析。
   --------------------------------------------------------------------- */

SELECT
    STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month,
    COUNT(DISTINCT o.order_id) AS cnt_orders
FROM orders o
INNER JOIN order_items oi
    ON o.order_id = oi.order_id
WHERE o.order_status NOT IN ('canceled', 'unavailable')
  AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
      BETWEEN '2017-01' AND '2018-08'
GROUP BY purchase_month
ORDER BY purchase_month;


/* ---------------------------------------------------------------------
   1.2 月度 GMV、订单数、客单价、环比增长及 GMV 同比增长

   GMV 从商品明细层级汇总，计算方式为 price + freight_value。
   月度订单量按 order_id 去重，每笔订单只计数一次。
   增长率以百分数数值表示（例如 12.5 代表 12.5%）。
   --------------------------------------------------------------------- */

WITH t1 AS (
    SELECT
        o.order_id,
        o.order_status,
        (oi.price + oi.freight_value) AS gmv,
        STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month
    FROM orders o
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
),
t2 AS (
    SELECT
        purchase_month,
        SUM(gmv) AS monthly_gmv,
        COUNT(DISTINCT order_id) AS cnt_orders
    FROM t1
    WHERE order_status NOT IN ('canceled', 'unavailable')
      AND purchase_month BETWEEN '2017-01' AND '2018-08'
    GROUP BY purchase_month
),
t3 AS (
    SELECT
        purchase_month,
        monthly_gmv,
        cnt_orders,
        monthly_gmv / NULLIF(cnt_orders, 0) AS monthly_aov,
        LAG(monthly_gmv, 1) OVER (
            ORDER BY purchase_month
        ) AS prev_month_gmv,
        LAG(cnt_orders, 1) OVER (
            ORDER BY purchase_month
        ) AS prev_month_orders,
        LAG(monthly_gmv / NULLIF(cnt_orders, 0), 1) OVER (
            ORDER BY purchase_month
        ) AS prev_month_aov,
        LAG(monthly_gmv, 12) OVER (
            ORDER BY purchase_month
        ) AS prev_year_gmv
    FROM t2
)
SELECT
    purchase_month,
    ROUND(monthly_gmv, 2) AS monthly_gmv,
    cnt_orders,
    ROUND(monthly_aov, 2) AS aov,
    ROUND(
        100.0 * (monthly_gmv - prev_month_gmv)
        / NULLIF(prev_month_gmv, 0), 2
    ) AS monthly_gmv_growth_pct,
    ROUND(
        100.0 * (cnt_orders - prev_month_orders)
        / NULLIF(prev_month_orders, 0), 2
    ) AS monthly_orders_growth_pct,
    ROUND(
        100.0 * (monthly_aov - prev_month_aov)
        / NULLIF(prev_month_aov, 0), 2
    ) AS monthly_aov_growth_pct,
    ROUND(
        100.0 * (monthly_gmv - prev_year_gmv)
        / NULLIF(prev_year_gmv, 0), 2
    ) AS yoy_gmv_pct
FROM t3
ORDER BY purchase_month;


/*
销售表现结论（与最终 Dashboard 口径一致）

- 分析期间为 2017-01 至 2018-08，共 20 个月。
- 总 GMV 为 BRL 15,683,706.74；有效且存在商品明细的订单为 97,905 张。
- 整体 AOV 为 BRL 160.19；整体订单 GMV 中位数为 BRL 105.28。
- 月度 GMV 在分析期内总体较 2017 年初明显提高，2017-11 出现阶段性高点；
  2018 年月度 GMV 维持在相对较高水平，但不同月份仍有波动。
- 同比增长仅能计算 2018-01 至 2018-08；不可将 2017 年月份解释为同比结果。

解释时应区分 GMV、订单量与 AOV：GMV 的变化既可能来自订单量变化，
也可能来自每笔订单金额变化。以上为描述性趋势，不代表因果关系。
*/


/* =====================================================================
   2. 商品品类分析
   ===================================================================== */


/* ---------------------------------------------------------------------
   2.1 数据清洗：将商品品类空字符串统一转换为 NULL
   --------------------------------------------------------------------- */

SELECT
    COUNT(*) AS blank_category_count
FROM products
WHERE product_category_name = '';

-- 将空字符串转换为 NULL；重复执行该 UPDATE 不会造成额外影响。
UPDATE products
SET product_category_name = NULL
WHERE product_category_name = '';

SELECT
    typeof(product_category_name) AS value_type,
    COUNT(*) AS row_count
FROM products
GROUP BY value_type;


/* ---------------------------------------------------------------------
   2.2 补全缺失的英文品类翻译

   检查商品表中非 NULL 的品类是否缺少英文翻译。
   对此前确认缺失的两个品类，仅在翻译表中不存在时才插入，
   因此本段 SQL 可以重复执行，不会重复添加记录。
   --------------------------------------------------------------------- */

SELECT
    p.product_category_name,
    COUNT(*) AS product_count
FROM products p
LEFT JOIN product_category_name pc
    ON p.product_category_name = pc.product_category_name
WHERE pc.product_category_name IS NULL
  AND p.product_category_name IS NOT NULL
GROUP BY p.product_category_name;


INSERT INTO product_category_name (
    product_category_name,
    product_category_name_english
)
SELECT
    'pc_gamer',
    'pc_gamer'
WHERE NOT EXISTS (
    SELECT 1
    FROM product_category_name
    WHERE product_category_name = 'pc_gamer'
);


INSERT INTO product_category_name (
    product_category_name,
    product_category_name_english
)
SELECT
    'portateis_cozinha_e_preparadores_de_alimentos',
    'portable_kitchen_and_food_processors'
WHERE NOT EXISTS (
    SELECT 1
    FROM product_category_name
    WHERE product_category_name =
          'portateis_cozinha_e_preparadores_de_alimentos'
);


-- 重新检查缺失的英文翻译；预期不返回任何记录。
SELECT
    p.product_category_name,
    COUNT(*) AS product_count
FROM products p
LEFT JOIN product_category_name pc
    ON p.product_category_name = pc.product_category_name
WHERE pc.product_category_name IS NULL
  AND p.product_category_name IS NOT NULL
GROUP BY p.product_category_name;


/* ---------------------------------------------------------------------
   2.3 品类 GMV、品类订单数、GMV 占比、累计 GMV 占比及 Top 10 品类

   品类订单数 = 包含该品类的去重订单数。
   品类 AOV = 品类 GMV / 品类订单数。
   累计 GMV 占比使用未四舍五入的 GMV 占比进行累计，
   仅在最终展示时四舍五入，避免累计误差。
   --------------------------------------------------------------------- */

WITH t1 AS (
    SELECT
        oi.order_id,
        oi.product_id,
        (oi.price + oi.freight_value) AS gmv,
        o.order_status,
        pc.product_category_name_english AS category
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    LEFT JOIN products p
        ON oi.product_id = p.product_id
    LEFT JOIN product_category_name pc
        ON p.product_category_name = pc.product_category_name
    WHERE STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
      AND o.order_status NOT IN ('canceled', 'unavailable')
),
category_summary AS (
    SELECT
        COALESCE(category, 'unknown') AS category,
        SUM(gmv) AS category_gmv,
        COUNT(DISTINCT order_id) AS total_category_orders
    FROM t1
    GROUP BY COALESCE(category, 'unknown')
),
category_share AS (
    SELECT
        category,
        category_gmv,
        total_category_orders,
        100.0 * category_gmv
            / NULLIF(SUM(category_gmv) OVER (), 0) AS gmv_pct_raw
    FROM category_summary
),
category_cumulative AS (
    SELECT
        category,
        category_gmv,
        total_category_orders,
        gmv_pct_raw,
        SUM(gmv_pct_raw) OVER (
            ORDER BY category_gmv DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_gmv_pct_raw
    FROM category_share
)
SELECT
    category,
    ROUND(category_gmv, 2) AS category_gmv,
    ROUND(gmv_pct_raw, 2) AS gmv_pct,
    ROUND(cumulative_gmv_pct_raw, 2) AS add_gmv_pct,
    total_category_orders AS total_order,
    ROUND(
        category_gmv / NULLIF(total_category_orders, 0), 2
    ) AS category_aov
FROM category_cumulative
ORDER BY category_gmv DESC
LIMIT 10;


/*
品类分析结论

- 品类 GMV、品类订单数及 Category AOV 均基于 2017-01 至 2018-08 的有效订单商品明细。
- Top 10 按品类 GMV 排序；GMV 占比与累计 GMV 占比用于观察品类销售贡献及集中程度。
- Category AOV = Category GMV / 包含该品类的去重订单数。由于一笔订单可能包含多个品类，
  Category AOV 不等同于整笔订单 AOV，也不应与整体 AOV 直接等同解读。
- 未能匹配品类名称的商品归入 unknown；解释品类结构时应留意该类别。

具体排名及占比应以本查询的当前输出为准，不沿用旧版的品类数量或占比记录。
*/


/* =====================================================================
   3. 订单金额分布
   ===================================================================== */


/* ---------------------------------------------------------------------
   3.1 整体订单 GMV 中位数

   先将商品明细层级的 GMV 汇总至每笔订单，再计算分析期间内
   所有符合条件订单的 GMV 中位数。
   --------------------------------------------------------------------- */

WITH t1 AS (
    SELECT
        oi.order_id,
        SUM(oi.price + oi.freight_value) AS order_gmv,
        o.order_purchase_timestamp
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    WHERE STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
      AND o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY oi.order_id
),
t2 AS (
    SELECT
        order_id,
        order_gmv,
        COUNT(*) OVER () AS n,
        ROW_NUMBER() OVER (ORDER BY order_gmv) AS rn
    FROM t1
)
SELECT
    ROUND(AVG(order_gmv), 2) AS median_order_gmv
FROM t2
WHERE rn IN ((n + 1) / 2, (n + 2) / 2);


/* ---------------------------------------------------------------------
   3.2 月度订单 GMV 中位数

   先将商品明细层级的 GMV 汇总至每笔订单，再按购买月份分别
   计算订单 GMV 中位数。
   --------------------------------------------------------------------- */

WITH t1 AS (
    SELECT
        oi.order_id,
        SUM(oi.price + oi.freight_value) AS order_gmv,
        STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    WHERE STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
      AND o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY oi.order_id
),
t2 AS (
    SELECT
        order_id,
        order_gmv,
        purchase_month,
        COUNT(*) OVER (
            PARTITION BY purchase_month
        ) AS n,
        ROW_NUMBER() OVER (
            PARTITION BY purchase_month
            ORDER BY order_gmv
        ) AS rn
    FROM t1
)
SELECT
    purchase_month,
    ROUND(AVG(order_gmv), 2) AS median_order_gmv
FROM t2
WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
GROUP BY purchase_month
ORDER BY purchase_month;


/*
订单金额分布结论

- 整体订单 GMV 中位数为 BRL 105.28；整体 AOV 为 BRL 160.19。
- 中位数明显低于平均客单价，说明订单金额分布存在右偏特征，较高金额订单会抬高平均值。
- 因此，描述典型订单金额时，建议同时报告 AOV 与 Median Order GMV。
- 月度中位数用于观察典型订单金额随时间的变化；具体月份数值以 3.2 查询输出为准。
*/
