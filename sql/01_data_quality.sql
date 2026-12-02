/* =========================================
   01_data_quality.sql
   目的：Olist 数据集的数据质量检查与清洗
   范围：9 张表全部检查，重点是空值形式、主键唯一性、
         表间孤立记录、异常值、时间逻辑
   说明：本文件只保留清洗/检查用途的最终查询；
         一次性调试用的探索查询已移至 scratch.sql
   ========================================= */

-- =========================================
-- 1. 字段类型检查与空值清洗
-- =========================================

-- 1.1 数值列类型检查：price、freight_value 均为 REAL，无文本或空值
SELECT typeof(price) AS t, COUNT(*) AS cnt FROM order_items GROUP BY t;
SELECT typeof(freight_value) AS t, COUNT(*) AS cnt FROM order_items GROUP BY t;

-- 1.2 日期列类型检查：均为 text，需进一步确认空值是否被存成 ''
SELECT typeof(order_approved_at) AS t, COUNT(*) AS cnt FROM orders GROUP BY t;
SELECT typeof(order_delivered_carrier_date) AS t, COUNT(*) AS cnt FROM orders GROUP BY t;
SELECT typeof(order_delivered_customer_date) AS t, COUNT(*) AS cnt FROM orders GROUP BY t;

-- 1.3 确认空值以 '' 形式存储的行数
SELECT
    SUM(CASE WHEN order_approved_at = '' THEN 1 ELSE 0 END)          AS approved_blank,
    SUM(CASE WHEN order_delivered_carrier_date = '' THEN 1 ELSE 0 END) AS carrier_blank,
    SUM(CASE WHEN order_delivered_customer_date = '' THEN 1 ELSE 0 END) AS customer_blank,
    SUM(CASE WHEN order_purchase_timestamp = '' THEN 1 ELSE 0 END)   AS purchase_blank,
    SUM(CASE WHEN order_estimated_delivery_date = '' THEN 1 ELSE 0 END) AS estimated_blank
FROM orders;
-- 结果：160 / 1,783 / 2,965 / 0 / 0

-- 1.4 清洗：将 '' 转为 NULL（执行前已备份 olist_backup.db）
UPDATE orders SET order_approved_at = NULL WHERE order_approved_at = '';
UPDATE orders SET order_delivered_carrier_date = NULL WHERE order_delivered_carrier_date = '';
UPDATE orders SET order_delivered_customer_date = NULL WHERE order_delivered_customer_date = '';
-- 修改前 '' 数量：160 / 1,783 / 2,965
-- 修改后验证：'' 数量为 0；typeof 中 null 数量：160 / 1,783 / 2,965，与修改前一致

/* 结论：
   - price、freight_value 无需清洗
   - 三个日期列的空值原为 ''，已清洗为 NULL，并通过行数核对确认无误
   - order_purchase_timestamp、order_estimated_delivery_date 均无空值
*/


-- =========================================
-- 2. 订单状态分布
-- =========================================

SELECT
    order_status AS status,
    COUNT(*) AS cnt,
    ROUND(100.0 * COUNT(*) / NULLIF((SELECT COUNT(*) FROM orders), 0), 2) AS status_pct
FROM orders
GROUP BY status
ORDER BY cnt DESC;
/*
status      | cnt    | status_pct
delivered   | 96,478 | 97.02
shipped     |  1,107 |  1.11
canceled    |    625 |  0.63
unavailable |    609 |  0.61
invoiced    |    314 |  0.32
processing  |    301 |  0.30
created     |      5 |  0.01
approved    |      2 |  0.00
*/
-- 处理决定：状态口径排除 canceled、unavailable 后共 98,207 张订单；其中 97,905 张存在商品明细，后者才纳入本项目销售及客户分析。


-- =========================================
-- 3. 主键唯一性检查
-- =========================================

-- 3.1 orders.order_id：无重复
SELECT COUNT(*) AS total_cnt, COUNT(DISTINCT order_id) AS total_order FROM orders;
-- 两者均为 99,441，order_id 可作为主键

-- 3.2 order_items：order_id 单独不唯一（一单多件），(order_id, order_item_id) 组合唯一
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_id) AS unique_order_id,
    COUNT(DISTINCT order_item_id) AS unique_item_id
FROM order_items;
-- 112,650 行，98,666 张订单，order_item_id 最大为 21（每单最多 21 件商品）

SELECT COUNT(*) FROM (SELECT DISTINCT order_id, order_item_id FROM order_items);
-- 结果 112,650，等于总行数，(order_id, order_item_id) 为唯一键

-- 3.3 order_reviews：review_id 本身不唯一，(review_id, order_id) 组合唯一
SELECT COUNT(*) AS total_review_rows, COUNT(DISTINCT review_id) AS total_unique_review_id
FROM order_reviews;
-- 99,224 行，98,410 个不同 review_id，814 行重复

SELECT COUNT(*) FROM (SELECT DISTINCT review_id, order_id FROM order_reviews);
-- 结果 99,224，等于总行数，(review_id, order_id) 为唯一键

/* 结论：
   - review_id 814 行重复：抽查发现同一条评价（评分、内容、日期相同）对应多张不同订单，
     可能与一次购物拆分为多张订单有关（详见调查过程 scratch.sql）；因此客户复购必须按不同购买自然日判断，而不能简单按订单数判断
   - 不删除这些行；以 (review_id, order_id) 作为该表唯一键
   - 待查：是否存在一张订单对应多条评价（将在第 6 天处理评分分析前确认，已在 05 中处理：取平均分）
*/


-- =========================================
-- 4. 真实复购客户数（最终统一口径）
-- =========================================

-- 真实客户以 customer_unique_id 识别；
-- 仅统计分析期间内、状态有效且存在商品明细的订单；
-- 同一自然日内的多笔订单只计为一个购买自然日。
WITH base_purchase_dates AS (
    SELECT DISTINCT
        c.customer_unique_id,
        DATE(o.order_purchase_timestamp) AS purchase_date
    FROM orders o
    INNER JOIN customers c
        ON o.customer_id = c.customer_id
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.order_purchase_timestamp >= '2017-01-01'
      AND o.order_purchase_timestamp < '2018-09-01'
),
customer_purchase_days AS (
    SELECT
        customer_unique_id,
        COUNT(DISTINCT purchase_date) AS purchase_days
    FROM base_purchase_dates
    GROUP BY customer_unique_id
)
SELECT
    SUM(CASE WHEN purchase_days >= 2 THEN 1 ELSE 0 END) AS repeat_customers,
    SUM(CASE WHEN purchase_days = 1 THEN 1 ELSE 0 END) AS one_time_customers,
    COUNT(*) AS total_customers,
    ROUND(
        100.0 * SUM(CASE WHEN purchase_days >= 2 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0), 2
    ) AS repeat_customer_pct
FROM customer_purchase_days;
-- 项目最终口径：Repeat Customers = 2,053（2.17%）；
-- One-time Customers = 92,650（97.83%）；Total Customers = 94,703。
-- 注意：以上为已核对的项目结果；如重新执行后数据源发生变化，应以查询结果为准。

-- =========================================
-- 5. 孤立记录检查
-- =========================================

-- 5.1 子表 → 主表（未逐项验证，Olist 一般无强制外键约束，建议抽查）
-- 本项目仅做了反向检查（5.2），子表→主表方向未系统性验证

-- 5.2 主表 → 子表：主表中找不到子表记录的数量
SELECT
    (SELECT COUNT(*) FROM orders o
        LEFT JOIN order_items oi ON o.order_id = oi.order_id
        WHERE oi.order_id IS NULL)             AS orders_no_items,
    (SELECT COUNT(*) FROM orders o
        LEFT JOIN order_payments op ON o.order_id = op.order_id
        WHERE op.order_id IS NULL)             AS orders_no_payment,
    (SELECT COUNT(*) FROM orders o
        LEFT JOIN order_reviews r ON o.order_id = r.order_id
        WHERE r.order_id IS NULL)              AS orders_no_review,
    (SELECT COUNT(*) FROM products p
        LEFT JOIN order_items oi ON p.product_id = oi.product_id
        WHERE oi.product_id IS NULL)           AS products_never_sold,
    (SELECT COUNT(*) FROM sellers s
        LEFT JOIN order_items oi ON s.seller_id = oi.seller_id
        WHERE oi.seller_id IS NULL)            AS sellers_no_sales;
-- 结果：775 / 1 / 768 / 0 / 0

-- 5.3 无商品明细订单的状态分布
SELECT o.order_status, COUNT(*) AS cnt
FROM orders o
LEFT JOIN order_items oi ON o.order_id = oi.order_id
WHERE oi.order_id IS NULL
GROUP BY o.order_status
ORDER BY cnt DESC;
-- unavailable 603、canceled 164（已被 GMV 口径排除）、created 5、invoiced 2、shipped 1（共 8 张；这些订单因无商品明细而不纳入相关销售分析）

/* 结论：
   - 775 张订单无商品明细，其中 767 张（99%）属于 canceled/unavailable，已被 GMV 口径排除，
     剩余 8 张在口径内但无明细，影响可忽略
   - 1 张订单无支付记录，768 张订单无评价（评分分析时用 LEFT JOIN，不影响订单计数）
   - products、sellers 表均为"只含有销售记录的实体"，无法用于分析滞销商品/零销量卖家
   - unavailable 状态几乎都没有商品明细，说明该状态代表订单未真正成立
*/


-- =========================================
-- 6. price / freight_value 异常值
-- =========================================

SELECT
    MIN(price) AS min_price, MAX(price) AS max_price, ROUND(AVG(price), 2) AS avg_price,
    SUM(CASE WHEN price <= 0 THEN 1 ELSE 0 END) AS price_le_0,
    MIN(freight_value) AS min_freight, MAX(freight_value) AS max_freight,
    ROUND(AVG(freight_value), 2) AS avg_freight,
    SUM(CASE WHEN freight_value = 0 THEN 1 ELSE 0 END) AS freight_eq_0
FROM order_items;
-- price: 0.85–6,735 BRL，无 ≤0；freight 为 0 的有 383 行（视为包邮）

SELECT price, freight_value, product_category_name AS product_category
FROM order_items oi
LEFT JOIN products p ON oi.product_id = p.product_id
ORDER BY price DESC LIMIT 5;
-- 最高价商品为家居、电脑、艺术品、小家电，运费同样偏高，判断为真实数据

/* 结论：
   - price、freight_value 均无异常，均不剔除
   - 因存在高价商品拉高均值，后续客单价分析需同时报告平均值和中位数
*/


-- =========================================
-- 7. 时间逻辑检查
-- =========================================

SELECT
    SUM(CASE WHEN order_delivered_customer_date < order_purchase_timestamp THEN 1 ELSE 0 END) AS delivered_earlier_than_purchased,
    SUM(CASE WHEN order_status = 'delivered' AND order_delivered_customer_date IS NULL THEN 1 ELSE 0 END) AS delivered_without_delivertime,
    SUM(CASE WHEN order_status <> 'delivered' AND order_delivered_customer_date IS NOT NULL THEN 1 ELSE 0 END) AS not_delivered_with_delivertime,
    SUM(CASE WHEN order_approved_at < order_purchase_timestamp THEN 1 ELSE 0 END) AS approved_earlier_than_purchased,
    SUM(CASE WHEN order_delivered_carrier_date < order_purchase_timestamp THEN 1 ELSE 0 END) AS carrier_earlier_than_purchased
FROM orders;

/* 结果与处理决定：
   检查项                          结果   处理决定
   送达早于下单                     0      —
   审批早于下单                     0      —
   交给物流早于下单                 166    计算卖家处理时长时排除
   delivered 但无送达时间           8      计算配送时长时排除
   非 delivered 却有送达时间        6      计算配送时长时只用 delivered 订单，自然排除
*/