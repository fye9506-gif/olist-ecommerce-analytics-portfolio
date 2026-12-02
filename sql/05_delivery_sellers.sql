/* =====================================================================
   05_delivery_sellers.sql

   目的
   分析 Olist 电商数据集中配送时效与客户评分之间的关系，并评估卖家配送表现。
   1. 订单层面：比较不同配送延迟区间的订单数量、订单占比及平均评分。
   2. 卖家层面：分析卖家订单量、GMV、平均配送天数、延迟率及平均订单评分。

   分析范围
   涉及数据表：orders、order_items、order_reviews
   分析时间范围：2017-01 至 2018-08（含首尾月份）

   统一业务口径
   - GMV = price + freight_value
   - 有效订单：排除 order_status 为 canceled、unavailable 的订单
   - 配送表现：仅统计 order_status = delivered 且实际送达日期、预计送达日期均有效的订单
   - 延迟天数 = 实际送达日期 - 预计送达日期
   - 延迟订单：实际送达日期晚于预计送达日期
   - 一笔订单存在多条评论时，先计算该订单的平均 review_score
   - 卖家表现按 seller_id + order_id 粒度计算，避免商品明细行重复加权
   - 卖家延迟率分母为具有有效实际送达日期和预计送达日期的已送达订单数
   - 无有效配送记录的卖家单独归类，不归入高延迟卖家

   文件说明
   本文件保留最终分析及验证查询；
   一次性探索查询统一存放在 scratch.sql。
   ===================================================================== */


/* =====================================================================
   1. 订单评分与配送延迟
   ===================================================================== */


/* ---------------------------------------------------------------------
   1.1 订单级平均评分

   一笔订单可能对应多条评论。
   先按 order_id 计算平均 review_score，确保每笔订单只保留一个订单评分。
   --------------------------------------------------------------------- */

SELECT
    order_id,
    ROUND(AVG(review_score), 2) AS order_score
FROM order_reviews
GROUP BY order_id;


/* ---------------------------------------------------------------------
   1.2 不同配送延迟区间的订单数量、占比及平均订单评分

   统计范围：
   - 2017-01 至 2018-08 的已送达订单
   - 实际送达日期、预计送达日期均不为空
   - 仅统计有评论记录的订单，以便计算平均订单评分

   延迟天数 = 实际送达日期 - 预计送达日期
   分段：
   - 准时或提前：延迟天数 <= 0
   - 延迟 1–3 天
   - 延迟 4–7 天
   - 延迟超过 7 天

   bucket_pct 的分母是符合上述条件且有订单评分的已送达订单数，
   不代表全部已送达订单的延迟率。
   --------------------------------------------------------------------- */

WITH score_tb AS (
    SELECT
        order_id,
        AVG(review_score) AS order_score
    FROM order_reviews
    GROUP BY order_id
),
delivered_days_tb AS (
    SELECT
        o.order_id,
        JULIANDAY(DATE(o.order_delivered_customer_date))
            - JULIANDAY(DATE(o.order_estimated_delivery_date)) AS delayed_days,
        st.order_score
    FROM orders o
    INNER JOIN score_tb st
        ON o.order_id = st.order_id
    WHERE o.order_status = 'delivered'
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
AND NULLIF(TRIM(o.order_delivered_customer_date), '') IS NOT NULL
AND NULLIF(TRIM(o.order_estimated_delivery_date), '') IS NOT NULL
),
bucketed_orders AS (
    SELECT
        order_id,
        order_score,
        delayed_days,
        CASE
            WHEN delayed_days <= 0 THEN '1_ontime_or_earlier'
            WHEN delayed_days BETWEEN 1 AND 3 THEN '2_delayed_1_3_days'
            WHEN delayed_days BETWEEN 4 AND 7 THEN '3_delayed_4_7_days'
            WHEN delayed_days > 7 THEN '4_delayed_more_than_7_days'
        END AS delay_bucket
    FROM delivered_days_tb
)
SELECT
    delay_bucket,
    COUNT(*) AS cnt_orders,
    ROUND(
        100.0 * COUNT(*)
        / NULLIF(SUM(COUNT(*)) OVER (), 0),
        2
    ) AS bucket_pct,
    ROUND(AVG(order_score), 2) AS avg_review_score
FROM bucketed_orders
GROUP BY delay_bucket
ORDER BY delay_bucket;

WITH score_tb AS (
    SELECT
        order_id,
        AVG(review_score) AS order_score
    FROM order_reviews
    GROUP BY order_id
),
delivered_days_tb AS (
    SELECT
        o.order_id,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date,
        DATE(o.order_delivered_customer_date) AS delivered_date,
        DATE(o.order_estimated_delivery_date) AS estimated_date,
        JULIANDAY(DATE(o.order_delivered_customer_date))
            - JULIANDAY(DATE(o.order_estimated_delivery_date)) AS delayed_days,
        st.order_score
    FROM orders o
    INNER JOIN score_tb st
        ON o.order_id = st.order_id
    WHERE o.order_status = 'delivered'
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
      AND NULLIF(TRIM(o.order_delivered_customer_date), '') IS NOT NULL
      AND NULLIF(TRIM(o.order_estimated_delivery_date), '') IS NOT NULL
)
SELECT *
FROM delivered_days_tb
WHERE delayed_days IS NULL;

/*
本查询用于观察不同配送延迟区间的订单平均评分。
解读时需要注意：
- 本查询只纳入已送达、实际及预计送达日期有效、且有评论记录的订单。
- 各延迟区间的 bucket_pct 分母为上述有评分订单，不是全部已送达订单。
- 延迟与评分之间的关系属于相关性观察，不能仅凭该结果认定配送延迟是评分下降的唯一原因。
- 应同时关注各区间订单数量，避免对样本量较小的区间作过度解释。

此前旧版记录的准时/提前送达占比、延迟订单占比及各延迟区间评分，
均需以本次重新运行的结果核对后再更新，不直接沿用旧数值。
*/


/* =====================================================================
   2. 卖家配送表现与客户评分
   ===================================================================== */


/* ---------------------------------------------------------------------
   2.1 按卖家延迟率分组，统计卖家数量及平均订单评分

   计算步骤：
   1. 先按 seller_id + order_id 汇总商品明细，形成唯一卖家-订单粒度。
   2. 卖家订单量及 GMV 使用分析期间内的有效订单。
   3. 配送天数、延迟订单数及延迟率仅使用已送达且配送日期有效的订单。
   4. 订单评分先按 order_id 聚合，再关联到卖家-订单粒度。
   5. 无有效配送记录的卖家单独归类。

   延迟率分组：
   - 0%（Zero Delay）
   - 大于 0% 至 5%（含 5%）
   - 大于 5% 至 10%（含 10%）
   - 大于 10%
   - 无有效配送数据

   平均订单评分只对有评论记录的卖家-订单计算；
   每个卖家-订单在平均值中只计一次，不按商品件数重复加权。
   --------------------------------------------------------------------- */

WITH seller_order_items AS (
    SELECT
        oi.seller_id,
        oi.order_id,
        SUM(oi.price + oi.freight_value) AS seller_order_gmv
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
    GROUP BY
        oi.seller_id,
        oi.order_id
),
seller_sales AS (
    SELECT
        seller_id,
        COUNT(DISTINCT order_id) AS cnt_orders,
        SUM(seller_order_gmv) AS seller_gmv
    FROM seller_order_items
    GROUP BY seller_id
),
score_tb AS (
    SELECT
        order_id,
        AVG(review_score) AS order_score
    FROM order_reviews
    GROUP BY order_id
),
seller_delivery_orders AS (
    SELECT
        soi.seller_id,
        soi.order_id,
        o.order_purchase_timestamp,
        JULIANDAY(DATE(o.order_delivered_customer_date))
            - JULIANDAY(DATE(o.order_purchase_timestamp)) AS delivered_days,
        JULIANDAY(DATE(o.order_delivered_customer_date))
            - JULIANDAY(DATE(o.order_estimated_delivery_date)) AS delayed_days,
        st.order_score
    FROM seller_order_items soi
    INNER JOIN orders o
        ON soi.order_id = o.order_id
    LEFT JOIN score_tb st
        ON soi.order_id = st.order_id
    WHERE o.order_status = 'delivered'
AND NULLIF(TRIM(o.order_delivered_customer_date), '') IS NOT NULL
AND NULLIF(TRIM(o.order_estimated_delivery_date), '') IS NOT NULL
),
seller_performance AS (
    SELECT
        seller_id,
        COUNT(*) AS cnt_valid_delivered_orders,
        ROUND(AVG(delivered_days), 2) AS avg_delivered_days,
        SUM(
            CASE WHEN delayed_days > 0 THEN 1 ELSE 0 END
        ) AS total_delayed_orders,
        AVG(order_score) AS avg_order_score
    FROM seller_delivery_orders
    GROUP BY seller_id
),
seller_metrics AS (
    SELECT
        ss.seller_id,
        ss.cnt_orders,
        ss.seller_gmv,
        sp.cnt_valid_delivered_orders,
        sp.avg_delivered_days,
        sp.total_delayed_orders,
        CASE
            WHEN sp.cnt_valid_delivered_orders > 0
            THEN 100.0 * sp.total_delayed_orders
                 / sp.cnt_valid_delivered_orders
            ELSE NULL
        END AS delayed_rate_pct,
        sp.avg_order_score
    FROM seller_sales ss
    LEFT JOIN seller_performance sp
        ON ss.seller_id = sp.seller_id
),
seller_bucketed AS (
    SELECT
        seller_id,
        cnt_orders,
        seller_gmv,
        cnt_valid_delivered_orders,
        avg_delivered_days,
        total_delayed_orders,
        delayed_rate_pct,
        avg_order_score,
        CASE
            WHEN delayed_rate_pct IS NULL
                THEN '5_no_valid_delivery_data'
            WHEN delayed_rate_pct = 0
                THEN '1_zero_delay'
            WHEN delayed_rate_pct > 0 AND delayed_rate_pct <= 5
                THEN '2_delay_rate_over_0_5'
            WHEN delayed_rate_pct > 5 AND delayed_rate_pct <= 10
                THEN '3_delay_rate_over_5_10'
            WHEN delayed_rate_pct > 10
                THEN '4_delay_rate_over_10'
        END AS delay_rate_bucket
    FROM seller_metrics
)
SELECT
    delay_rate_bucket,
    COUNT(*) AS nb_seller,
    ROUND(
        100.0 * COUNT(*)
        / NULLIF(SUM(COUNT(*)) OVER (), 0),
        2
    ) AS seller_pct,
    ROUND(AVG(avg_order_score), 2) AS avg_score
FROM seller_bucketed
GROUP BY delay_rate_bucket
ORDER BY delay_rate_bucket;

/* ---------------------------------------------------------------------
   2.2 单个卖家表现：延迟率、订单评分

   --------------------------------------------------------------------- */

WITH seller_order_items AS (
    SELECT
        oi.seller_id,
        oi.order_id,
        SUM(oi.price + oi.freight_value) AS seller_order_gmv
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
    GROUP BY
        oi.seller_id,
        oi.order_id
),
seller_sales AS (
    SELECT
        seller_id,
        COUNT(DISTINCT order_id) AS cnt_orders,
        SUM(seller_order_gmv) AS seller_gmv
    FROM seller_order_items
    GROUP BY seller_id
),
score_tb AS (
    SELECT
        order_id,
        AVG(review_score) AS order_score
    FROM order_reviews
    GROUP BY order_id
),
seller_delivery_orders AS (
    SELECT
        soi.seller_id,
        soi.order_id,
        JULIANDAY(DATE(o.order_delivered_customer_date))
            - JULIANDAY(DATE(o.order_purchase_timestamp)) AS delivered_days,
        JULIANDAY(DATE(o.order_delivered_customer_date))
            - JULIANDAY(DATE(o.order_estimated_delivery_date)) AS delayed_days,
        st.order_score
    FROM seller_order_items soi
    INNER JOIN orders o
        ON soi.order_id = o.order_id
    LEFT JOIN score_tb st
        ON soi.order_id = st.order_id
    WHERE o.order_status = 'delivered'
      AND NULLIF(TRIM(o.order_delivered_customer_date), '') IS NOT NULL
      AND NULLIF(TRIM(o.order_estimated_delivery_date), '') IS NOT NULL
),
seller_performance AS (
    SELECT
        seller_id,
        COUNT(*) AS cnt_valid_delivered_orders,
        ROUND(AVG(delivered_days), 2) AS avg_delivered_days,
        SUM(
            CASE WHEN delayed_days > 0 THEN 1 ELSE 0 END
        ) AS total_delayed_orders,
        ROUND(AVG(order_score), 2) AS avg_order_score
    FROM seller_delivery_orders
    GROUP BY seller_id
),
seller_metrics AS (
    SELECT
        ss.seller_id,
        ss.cnt_orders,
        ROUND(ss.seller_gmv, 2) AS seller_gmv,
        sp.cnt_valid_delivered_orders,
        sp.avg_delivered_days,
        sp.total_delayed_orders,
        ROUND(
            100.0 * sp.total_delayed_orders
            / NULLIF(sp.cnt_valid_delivered_orders, 0),
            2
        ) AS delayed_rate_pct,
        sp.avg_order_score,
        CASE
            WHEN sp.cnt_valid_delivered_orders IS NULL
                THEN '5_no_valid_delivery_data'
            WHEN 100.0 * sp.total_delayed_orders
                 / sp.cnt_valid_delivered_orders = 0
                THEN '1_zero_delay'
            WHEN 100.0 * sp.total_delayed_orders
                 / sp.cnt_valid_delivered_orders > 0
             AND 100.0 * sp.total_delayed_orders
                 / sp.cnt_valid_delivered_orders <= 5
                THEN '2_delay_rate_over_0_5'
            WHEN 100.0 * sp.total_delayed_orders
                 / sp.cnt_valid_delivered_orders > 5
             AND 100.0 * sp.total_delayed_orders
                 / sp.cnt_valid_delivered_orders <= 10
                THEN '3_delay_rate_over_5_10'
            ELSE '4_delay_rate_over_10'
        END AS delay_rate_bucket
    FROM seller_sales ss
    LEFT JOIN seller_performance sp
        ON ss.seller_id = sp.seller_id
)
SELECT *
FROM seller_metrics
ORDER BY seller_gmv DESC;



/*
卖家配送表现与订单评分结论（分组口径更新版）

卖家销售指标基于分析期间内状态有效且存在商品明细的订单；
配送指标仅基于 delivered 且实际送达日期、预计送达日期均有效的订单。
延迟率分母为卖家有效配送订单数；没有有效配送记录的卖家单独归类。

本版本不设置最低有效配送订单数门槛，所有具有有效配送记录的卖家均参与分组。
延迟率分为五类：
- 0%：Zero Delay
- >0% 至 5%：Low Delay
- >5% 至 10%：Moderate Delay
- >10%：High Delay
- 无有效配送数据：No Valid Delivery Data

卖家占比以全部卖家为分母，因此各组占比包含无有效配送数据的卖家。
平均订单评分只基于有评论记录的卖家-订单计算；没有评分记录的卖家不会贡献评分均值。

注意：原有三档分组对应的卖家数量、占比及平均评分不再适用于本分组方案。
请重新运行 2.1 和 2.2，并用新结果更新 Power BI 与项目总结。

解读时应注意：低订单量卖家的延迟率更容易受少量订单影响；本分析保留全部卖家，
以展示完整卖家分布，但不应将分组差异直接解释为因果关系。
*/
