/* =====================================================================
   03_repurchase_rfm.sql

   目的
   分析 Olist 电商数据集的客户复购行为及 RFM 客户分层。
   1. 复购分析：单次购买客户与真实复购客户的人数、占比、GMV、
      人均 GMV、复购间隔天数及复购间隔分布。
   2. RFM 分层：根据最近购买时间、不同购买自然日数及客户 GMV
      对客户进行分层，并统计各层客户人数、GMV 及相关指标。

   分析范围
   涉及数据表：orders、order_items、customers

   统一业务口径
   - GMV = price + freight_value
   - 有效订单：排除 order_status 为 canceled、unavailable 的订单
   - 分析时间范围：2017-01 至 2018-08（含首尾月份）
   - 客户购买行为只统计存在 order_items 明细的有效订单
   - 客户唯一标识：customer_unique_id
   - One-time Customer：分析期间只有一个不同购买自然日的客户
   - Repeat Customer：分析期间至少有两个不同购买自然日的客户
   - 同一自然日内的多笔订单不视为真实复购
   - RFM Frequency：不同购买自然日的数量，而非订单数量
   - RFM Recency 基准日：2018-09-01

   文件说明
   本文件保留最终分析及验证查询；
   一次性探索查询统一存放在 scratch.sql。
   ===================================================================== */


/* =====================================================================
   1. 客户复购行为分析
   ===================================================================== */


/* ---------------------------------------------------------------------
   1.1 单次购买客户与真实复购客户

   按客户在分析期间内的不同购买自然日数分类：
   - One-time Customer：purchase_days = 1
   - Repeat Customer：purchase_days >= 2

   同一天购买多笔订单只计为一个购买自然日。
   客户 GMV 按商品明细 price + freight_value 汇总。
   --------------------------------------------------------------------- */

WITH base_orders AS (
    SELECT
        c.customer_unique_id,
        o.order_id,
        DATE(o.order_purchase_timestamp) AS purchase_date,
        oi.price + oi.freight_value AS gmv
    FROM orders o
    INNER JOIN customers c
        ON o.customer_id = c.customer_id
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
),
customer_gmv AS (
    SELECT
        customer_unique_id,
        SUM(gmv) AS customer_gmv
    FROM base_orders
    GROUP BY customer_unique_id
),
customer_purchase_days AS (
    SELECT
        customer_unique_id,
        COUNT(DISTINCT purchase_date) AS purchase_days
    FROM base_orders
    GROUP BY customer_unique_id
),
customer_profile AS (
    SELECT
        g.customer_unique_id,
        d.purchase_days,
        g.customer_gmv,
        CASE
            WHEN d.purchase_days = 1 THEN 'One-time Customer'
            ELSE 'Repeat Customer'
        END AS customer_type
    FROM customer_gmv g
    INNER JOIN customer_purchase_days d
        ON g.customer_unique_id = d.customer_unique_id
),
summary AS (
    SELECT
        COUNT(*) AS total_customers,
        SUM(CASE
            WHEN customer_type = 'One-time Customer' THEN 1
            ELSE 0
        END) AS total_onetime_customers,
        SUM(CASE
            WHEN customer_type = 'Repeat Customer' THEN 1
            ELSE 0
        END) AS total_rebuy_customers,
        SUM(CASE
            WHEN customer_type = 'One-time Customer' THEN customer_gmv
            ELSE 0
        END) AS total_onetime_customer_gmv,
        SUM(CASE
            WHEN customer_type = 'Repeat Customer' THEN customer_gmv
            ELSE 0
        END) AS total_rebuy_customer_gmv,
        SUM(customer_gmv) AS total_customer_gmv
    FROM customer_profile
)
SELECT
    total_onetime_customers,
    ROUND(
        100.0 * total_onetime_customers
        / NULLIF(total_customers, 0), 2
    ) AS onetime_customers_pct,
    ROUND(total_onetime_customer_gmv, 2) AS total_onetime_customer_gmv,
    ROUND(
        100.0 * total_onetime_customer_gmv
        / NULLIF(total_customer_gmv, 0), 2
    ) AS onetime_gmv_pct,
    ROUND(
        total_onetime_customer_gmv
        / NULLIF(total_onetime_customers, 0), 2
    ) AS onetime_ARPU,
    total_rebuy_customers,
    ROUND(
        100.0 * total_rebuy_customers
        / NULLIF(total_customers, 0), 2
    ) AS rebuy_customers_pct,
    ROUND(total_rebuy_customer_gmv, 2) AS total_rebuy_customer_gmv,
    ROUND(
        100.0 * total_rebuy_customer_gmv
        / NULLIF(total_customer_gmv, 0), 2
    ) AS rebuy_gmv_pct,
    ROUND(
        total_rebuy_customer_gmv
        / NULLIF(total_rebuy_customers, 0), 2
    ) AS rebuy_customers_ARPU,
    total_customers,
    ROUND(total_customer_gmv, 2) AS total_customer_gmv,
    ROUND(
        total_customer_gmv
        / NULLIF(total_customers, 0), 2
    ) AS avg_customers_ARPU
FROM summary;


/* ---------------------------------------------------------------------
   1.2 真实复购客户的复购间隔天数

   对每位客户先提取不同购买自然日，再取：
   - first_purchase_date：首次购买自然日
   - second_purchase_date：第二个不同购买自然日

   复购间隔 = 第二个不同购买自然日 - 首次购买自然日。
   同日拆单不会产生 0 天复购间隔。
   --------------------------------------------------------------------- */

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
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
),
ranked_purchase_dates AS (
    SELECT
        customer_unique_id,
        purchase_date,
        ROW_NUMBER() OVER (
            PARTITION BY customer_unique_id
            ORDER BY purchase_date
        ) AS purchase_day_rank
    FROM base_purchase_dates
),
customer_first_second_dates AS (
    SELECT
        customer_unique_id,
        MAX(CASE
            WHEN purchase_day_rank = 1 THEN purchase_date
        END) AS first_purchase_date,
        MAX(CASE
            WHEN purchase_day_rank = 2 THEN purchase_date
        END) AS second_purchase_date
    FROM ranked_purchase_dates
    GROUP BY customer_unique_id
),
repurchase_intervals AS (
    SELECT
        customer_unique_id,
        first_purchase_date,
        second_purchase_date,
        JULIANDAY(second_purchase_date)
            - JULIANDAY(first_purchase_date) AS repurchase_gap_days
    FROM customer_first_second_dates
    WHERE second_purchase_date IS NOT NULL
)
SELECT
    COUNT(*) AS repeat_customers,
    ROUND(AVG(repurchase_gap_days), 2) AS avg_repurchase_gap_days,
    ROUND(MAX(repurchase_gap_days), 2) AS max_repurchase_gap_days,
    ROUND(MIN(repurchase_gap_days), 2) AS min_repurchase_gap_days
FROM repurchase_intervals;


/* ---------------------------------------------------------------------
   1.3 真实复购客户的复购间隔分布

   仅统计每位真实复购客户的首次复购间隔。
   时间区间：
   - 1–30 天
   - 31–90 天
   - 91–180 天
   - 超过 180 天

   由于复购定义要求两个不同购买自然日，分布中不再包含 day 0。
   各区间占比的分母为真实复购客户数。
   --------------------------------------------------------------------- */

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
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
),
ranked_purchase_dates AS (
    SELECT
        customer_unique_id,
        purchase_date,
        ROW_NUMBER() OVER (
            PARTITION BY customer_unique_id
            ORDER BY purchase_date
        ) AS purchase_day_rank
    FROM base_purchase_dates
),
customer_first_second_dates AS (
    SELECT
        customer_unique_id,
        MAX(CASE
            WHEN purchase_day_rank = 1 THEN purchase_date
        END) AS first_purchase_date,
        MAX(CASE
            WHEN purchase_day_rank = 2 THEN purchase_date
        END) AS second_purchase_date
    FROM ranked_purchase_dates
    GROUP BY customer_unique_id
),
repurchase_intervals AS (
    SELECT
        customer_unique_id,
        JULIANDAY(second_purchase_date)
            - JULIANDAY(first_purchase_date) AS repurchase_gap_days
    FROM customer_first_second_dates
    WHERE second_purchase_date IS NOT NULL
),
bucketed_repurchase AS (
    SELECT
        customer_unique_id,
        repurchase_gap_days,
        CASE
            WHEN repurchase_gap_days BETWEEN 1 AND 30
                THEN '1-30 days'
            WHEN repurchase_gap_days BETWEEN 31 AND 90
                THEN '31-90 days'
            WHEN repurchase_gap_days BETWEEN 91 AND 180
                THEN '91-180 days'
            WHEN repurchase_gap_days > 180
                THEN '>180 days'
        END AS gap_days_bucket
    FROM repurchase_intervals
)
SELECT
    gap_days_bucket AS gap,
    COUNT(*) AS nb_customers,
    ROUND(
        100.0 * COUNT(*)
        / NULLIF((SELECT COUNT(*) FROM repurchase_intervals), 0), 2
    ) AS pct
FROM bucketed_repurchase
WHERE gap_days_bucket IS NOT NULL
GROUP BY gap_days_bucket
ORDER BY
    CASE gap_days_bucket
        WHEN '1-30 days' THEN 1
        WHEN '31-90 days' THEN 2
        WHEN '91-180 days' THEN 3
        WHEN '>180 days' THEN 4
    END;


/*
真实复购分析结论（最终统一口径）

客户以 customer_unique_id 去重，且仅纳入 2017-01 至 2018-08 期间、
状态有效并存在商品明细的订单。真实复购按不同购买自然日定义：
同一天内的多笔订单只算一个购买日；至少在两个不同自然日购买才属于 Repeat Customer。

已核对的项目结果：
- Total Customers：94,703
- One-time Customers：92,650，占 97.83%
- Repeat Customers：2,053，占 2.17%
- One-time Customers GMV：BRL 15,023,707.08，占 95.79%
- Repeat Customers GMV：BRL 659,999.66，占 4.21%
- Total Customer GMV：BRL 15,683,706.74

首次复购间隔按首次购买自然日至第二个不同购买自然日计算，
因此不会出现由同日拆单造成的 0 天间隔。
复购间隔分布的已核对占比为：1–30 天 29.81%，31–90 天 25.23%，
91–180 天 21.14%，超过 180 天 23.82%。
各区间占比以真实复购客户为分母，四舍五入后合计可能与 100% 有轻微差异。

业务解读：
复购客户人数占比较低，但其 GMV 贡献占比高于人数占比，
说明复购客户的平均 GMV 贡献高于单次购买客户。
可将首购后的客户触达与复购激励作为运营方向；上述数据本身不能证明
某项营销活动会带来复购提升。
*/


/* =====================================================================
   2. RFM 客户分层
   ===================================================================== */


/* ---------------------------------------------------------------------
   2.1 RFM 客户分层及统计

   Recency（R）：距离最近一次购买的天数，基准日为 2018-09-01。
                 recency_days 越小，代表客户最近购买越近。
   Frequency（F）：分析期间不同购买自然日的数量。
                   1 天 = F1；2 天 = F2；3 天及以上 = F3。
   Monetary（M）：分析期间客户累计 GMV，GMV = price + freight_value。

   R、M 分别按五分位数（NTILE(5)）评分，再划分为 high / low：
   - R：r_score 4–5 为 high，1–3 为 low
   - F：f_score 2–3 为 high，1 为 low
   - M：m_score 4–5 为 high，1–3 为 low

   最终保留原有 8 类客户分层结构，重新计算各层指标。
   --------------------------------------------------------------------- */

WITH base_orders AS (
    SELECT
        c.customer_unique_id,
        o.order_id,
        DATE(o.order_purchase_timestamp) AS purchase_date,
        o.order_purchase_timestamp,
        oi.price + oi.freight_value AS gmv
    FROM orders o
    INNER JOIN customers c
        ON o.customer_id = c.customer_id
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
),
customer_summary AS (
    SELECT
        customer_unique_id,
        COUNT(DISTINCT purchase_date) AS frequency,
        SUM(gmv) AS monetary,
        MAX(order_purchase_timestamp) AS last_order_date
    FROM base_orders
    GROUP BY customer_unique_id
),
rfm AS (
    SELECT
        customer_unique_id,
        JULIANDAY('2018-09-01')
            - JULIANDAY(DATE(last_order_date)) AS recency_days,
        frequency,
        monetary
    FROM customer_summary
),
rfm_score AS (
    SELECT
        customer_unique_id,
        recency_days,
        NTILE(5) OVER (
            ORDER BY recency_days DESC
        ) AS r_score,
        frequency,
        CASE
            WHEN frequency = 1 THEN 1
            WHEN frequency = 2 THEN 2
            ELSE 3
        END AS f_score,
        monetary,
        NTILE(5) OVER (
            ORDER BY monetary
        ) AS m_score
    FROM rfm
),
rfm_level AS (
    SELECT
        customer_unique_id,
        recency_days,
        CASE
            WHEN r_score <= 3 THEN 'low'
            ELSE 'high'
        END AS r_level,
        frequency,
        CASE
            WHEN f_score = 1 THEN 'low'
            ELSE 'high'
        END AS f_level,
        monetary,
        CASE
            WHEN m_score <= 3 THEN 'low'
            ELSE 'high'
        END AS m_level
    FROM rfm_score
),
customer_segment AS (
    SELECT
        customer_unique_id,
        recency_days,
        monetary,
        CASE
            WHEN r_level = 'high'
             AND f_level = 'high'
             AND m_level = 'high'
                THEN '1_important_value'
            WHEN r_level = 'low'
             AND f_level = 'high'
             AND m_level = 'high'
                THEN '2_important_retain'
            WHEN r_level = 'high'
             AND f_level = 'low'
             AND m_level = 'high'
                THEN '3_important_develop'
            WHEN r_level = 'low'
             AND f_level = 'low'
             AND m_level = 'high'
                THEN '4_important_win_back'
            WHEN r_level = 'high'
             AND f_level = 'high'
             AND m_level = 'low'
                THEN '5_general_value'
            WHEN r_level = 'low'
             AND f_level = 'high'
             AND m_level = 'low'
                THEN '6_general_retain'
            WHEN r_level = 'high'
             AND f_level = 'low'
             AND m_level = 'low'
                THEN '7_general_develop'
            WHEN r_level = 'low'
             AND f_level = 'low'
             AND m_level = 'low'
                THEN '8_general_win_back'
        END AS customer_segment
    FROM rfm_level
)
SELECT
    customer_segment,
    COUNT(DISTINCT customer_unique_id) AS nb_customers,
    ROUND(
        100.0 * COUNT(DISTINCT customer_unique_id)
        / NULLIF(
            SUM(COUNT(DISTINCT customer_unique_id)) OVER (), 0
        ), 2
    ) AS nb_customers_pct,
    ROUND(SUM(monetary), 2) AS segment_gmv,
    ROUND(
        100.0 * SUM(monetary)
        / NULLIF(SUM(SUM(monetary)) OVER (), 0), 2
    ) AS segment_gmv_pct,
    ROUND(AVG(recency_days), 2) AS avg_segment_recency_days,
    ROUND(
        SUM(monetary)
        / NULLIF(COUNT(DISTINCT customer_unique_id), 0), 2
    ) AS gmv_contribution_per_customer
FROM customer_segment
GROUP BY customer_segment
ORDER BY customer_segment;


/*
RFM 客户分层结论与解释

本次 RFM Frequency 使用分析期间内不同购买自然日的数量，而非订单数量；
同一天拆分的多笔订单不会提高 Frequency。Recency 基准日为 2018-09-01，
Monetary 为分析期间累计 GMV。

分层结果应按本查询输出解释。Dashboard 中已核对的高价值客户为 37,880 人，
High-value GMV Contribution 为 73.55%。
“高价值客户”是本项目 RFM 分层规则下的汇总称谓，不代表客户未来价值的确定预测。

运营方向：
- 对近期购买、购买自然日较少但 GMV 较高的客户，可测试首购后复购激励。
- 对历史 GMV 贡献较高但近期未购买的客户，可测试召回活动。
- 对 R、F、M 均较高的客户，应关注持续体验与关系维护。

具体分层人数、GMV 占比及优先级以本查询输出为准。
*/
