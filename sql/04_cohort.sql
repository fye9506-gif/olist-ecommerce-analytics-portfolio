/* =====================================================================
   04_cohort.sql

   目的
   分析 Olist 电商数据集的客户同期群留存表现，并统计每月历史复购客户数。
   1. 逐月同期群留存：按客户首次购买月份划分 cohort，观察后续月份活跃情况。
   2. 整体同期群留存：合并所有 cohort，观察不同月龄的整体留存趋势。
   3. 月度历史复购客户：统计当月购买且在当月之前至少一个自然日已有购买记录的客户。

   分析范围
   涉及数据表：orders、order_items、customers

   统一业务口径
   - 有效订单：排除 order_status 为 canceled、unavailable 的订单
   - 分析时间范围：2017-01 至 2018-08（含首尾月份）
   - 客户购买行为只统计存在 order_items 明细的有效订单
   - 客户唯一标识：customer_unique_id
   - 活跃客户：当月至少有一笔符合条件的有效订单
   - Cohort：按客户在分析期间内的首次购买月份划分
   - M0：客户首次购买所在月份
   - 留存率：对应 cohort 在指定 month_offset 的活跃客户数 / 该 cohort 的 M0 客户数
   - Monthly Repeat Customers：当月购买，且当月之前至少一个自然日已有购买记录的客户
   - 月度历史复购客户统计仅依据本文件所定义的分析时间范围内的购买历史

   文件说明
   本文件保留最终分析及验证查询；
   一次性探索查询统一存放在 scratch.sql。
   ===================================================================== */


/* =====================================================================
   1. 同期群留存分析
   ===================================================================== */


/* ---------------------------------------------------------------------
   1.1 逐月同期群留存

   先建立客户-购买月份去重基础表，再按客户首次购买月份划分 cohort。
   M0 为首购月；M1、M2 等表示首购后的第 1、2 个自然月。
   结果以 cohort 为行，展示 M0 至 M12 留存率。
   --------------------------------------------------------------------- */

WITH t1 AS (
    SELECT DISTINCT
        c.customer_unique_id,
        STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    INNER JOIN customers c
        ON o.customer_id = c.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
),
first_month AS (
    SELECT
        customer_unique_id,
        MIN(purchase_month) AS first_purchase_month
    FROM t1
    GROUP BY customer_unique_id
),
m0 AS (
    SELECT
        first_purchase_month,
        COUNT(DISTINCT customer_unique_id) AS m0_customers
    FROM first_month
    GROUP BY first_purchase_month
),
cohort AS (
    SELECT
        t1.customer_unique_id,
        t1.purchase_month,
        f.first_purchase_month,
        12 * (
            CAST(SUBSTR(t1.purchase_month, 1, 4) AS INTEGER)
            - CAST(SUBSTR(f.first_purchase_month, 1, 4) AS INTEGER)
        ) + (
            CAST(SUBSTR(t1.purchase_month, 6, 2) AS INTEGER)
            - CAST(SUBSTR(f.first_purchase_month, 6, 2) AS INTEGER)
        ) AS month_offset
    FROM t1
    INNER JOIN first_month f
        ON t1.customer_unique_id = f.customer_unique_id
),
cohort_size AS (
    SELECT
        first_purchase_month,
        month_offset,
        COUNT(DISTINCT customer_unique_id) AS active_customers
    FROM cohort
    GROUP BY first_purchase_month, month_offset
)
SELECT
    cs.first_purchase_month,
    m.m0_customers,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 0 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m0,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 1 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m1,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 2 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m2,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 3 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m3,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 4 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m4,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 5 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m5,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 6 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m6,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 7 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m7,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 8 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m8,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 9 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m9,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 10 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m10,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 11 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m11,
    ROUND(
        100.0 * SUM(CASE WHEN cs.month_offset = 12 THEN cs.active_customers END)
        / NULLIF(m.m0_customers, 0), 2
    ) AS m12
FROM cohort_size cs
LEFT JOIN m0 m
    ON cs.first_purchase_month = m.first_purchase_month
GROUP BY
    cs.first_purchase_month,
    m.m0_customers
ORDER BY cs.first_purchase_month;


/*

逐月同期群留存用于观察不同首购月份客户的后续活跃情况。
解读时应注意：
- 不同 cohort 的 M0 客户规模不同，不能只比较留存率而忽略样本人数。
- 越靠后的 cohort 可观察到的后续月份越少；空白或 NULL 不代表留存率为 0。
- 单月留存率的微小差异可能来自活跃客户人数较少，不宜直接解释为大促带来客户质量差异。
- 对 2017-11 等促销月份 cohort 的表现，应结合样本规模和可观察月龄谨慎判断。


*/



/* ---------------------------------------------------------------------
   1.2 整体同期群留存

   将所有 Cohort 按 month_offset 合并，观察不同月龄的整体留存趋势。

   统计口径：
   - 分母：分析期间内所有 Cohort 的 M0 客户总数。
   - 分子：对应 month_offset 仍有购买行为的去重客户数。
   - Month Offset 0–19：覆盖 2017-01 至 2018-08 的完整观察范围。
   - 如果某个月龄处于观察范围内，但没有客户回来购买，则显示 0。
   - 超出观察范围的月份不纳入本次统计。

   注意：
   该指标是各月龄活跃客户数 / 全部 Cohort 客户数，
   不是各 Cohort 留存率的简单平均值。
   --------------------------------------------------------------------- */

WITH RECURSIVE
t1 AS (
    SELECT DISTINCT
        c.customer_unique_id,
        STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month
    FROM order_items oi
    INNER JOIN orders o
        ON oi.order_id = o.order_id
    INNER JOIN customers c
        ON o.customer_id = c.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp) BETWEEN '2017-01' AND '2018-08'
),
first_month AS (
    SELECT
        customer_unique_id,
        MIN(purchase_month) AS first_purchase_month
    FROM t1
    GROUP BY customer_unique_id
),
cohort AS (
    SELECT
        t1.customer_unique_id,
        t1.purchase_month,
        f.first_purchase_month,
        12 * (
            CAST(SUBSTR(t1.purchase_month, 1, 4) AS INTEGER)
            - CAST(SUBSTR(f.first_purchase_month, 1, 4) AS INTEGER)
        ) + (
            CAST(SUBSTR(t1.purchase_month, 6, 2) AS INTEGER)
            - CAST(SUBSTR(f.first_purchase_month, 6, 2) AS INTEGER)
        ) AS month_offset
    FROM t1
    INNER JOIN first_month f
        ON t1.customer_unique_id = f.customer_unique_id
),
cohort_size AS (
    SELECT
        first_purchase_month,
        month_offset,
        COUNT(DISTINCT customer_unique_id) AS active_customers
    FROM cohort
    GROUP BY first_purchase_month, month_offset
),
offset_size AS (
    SELECT
        month_offset,
        SUM(active_customers) AS active_customers
    FROM cohort_size
    GROUP BY month_offset
),
total_cohort_customers AS (
    SELECT COUNT(*) AS total_customers
    FROM first_month
),
month_offsets AS (
    SELECT 0 AS month_offset
    UNION ALL
    SELECT month_offset + 1
    FROM month_offsets
    WHERE month_offset < 19
)
SELECT
    m.month_offset,
    COALESCE(o.active_customers, 0) AS active_customers,
    ROUND(
        100.0 * COALESCE(o.active_customers, 0) / NULLIF(t.total_customers, 0),
        2
    ) AS retention_rate
FROM month_offsets m
LEFT JOIN offset_size o
    ON m.month_offset = o.month_offset
CROSS JOIN total_cohort_customers t
ORDER BY m.month_offset;


/* =====================================================================
   2. 月度历史复购客户
   ===================================================================== */


/* ---------------------------------------------------------------------
   2.1 月度历史复购客户数及占比

   Monthly Repeat Customers 定义：
   当月有购买，且在当月开始之前至少一个自然日已有购买记录的客户。

   统计口径：
   - 以 customer_unique_id + purchase_month 去重；
   - 历史购买只检查分析时间范围内的有效订单及商品明细；
   - 同月首次购买的客户不计入该月历史复购客户；
   - 同一天拆分多笔订单不会重复计数。

   输出：
   - monthly_active_customers：当月活跃客户数
   - monthly_repeat_customers：当月历史复购客户数
   - monthly_repeat_customer_pct：历史复购客户 / 当月活跃客户
   --------------------------------------------------------------------- */

WITH base_customer_months AS (
    SELECT DISTINCT
        c.customer_unique_id,
        DATE(o.order_purchase_timestamp) AS purchase_date,
        STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month
    FROM orders o
    INNER JOIN customers c
        ON o.customer_id = c.customer_id
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND STRFTIME('%Y-%m', o.order_purchase_timestamp)
          BETWEEN '2017-01' AND '2018-08'
),
monthly_active AS (
    SELECT
        purchase_month,
        COUNT(DISTINCT customer_unique_id) AS monthly_active_customers
    FROM base_customer_months
    GROUP BY purchase_month
),
monthly_repeat AS (
    SELECT
        current_month.purchase_month,
        COUNT(DISTINCT current_month.customer_unique_id)
            AS monthly_repeat_customers
    FROM base_customer_months current_month
    WHERE EXISTS (
        SELECT 1
        FROM base_customer_months previous_purchase
        WHERE previous_purchase.customer_unique_id =
              current_month.customer_unique_id
          AND previous_purchase.purchase_date <
              DATE(current_month.purchase_month || '-01')
    )
    GROUP BY current_month.purchase_month
)
SELECT
    a.purchase_month,
    a.monthly_active_customers,
    COALESCE(r.monthly_repeat_customers, 0)
        AS monthly_repeat_customers,
    ROUND(
        100.0 * COALESCE(r.monthly_repeat_customers, 0)
        / NULLIF(a.monthly_active_customers, 0), 2
    ) AS monthly_repeat_customer_pct
FROM monthly_active a
LEFT JOIN monthly_repeat r
    ON a.purchase_month = r.purchase_month
ORDER BY a.purchase_month;


/*
月度历史复购客户结论与解释

Monthly Repeat Customers 指当月有购买，且在当月开始之前至少一个自然日
已有购买记录的客户。该指标衡量当月活跃客户中有历史购买经验的客户占比，
并不等同于“客户在当月内发生了第二笔订单”。

- 分母为当月活跃客户数，而不是分析期间的全部客户数。
- 客户当月首次购买，即使同月发生多笔订单，也不计入当月历史复购客户。
- 客户在此前月份购买、当月再次购买，则计入当月历史复购客户。
- 历史购买只在本文件规定的 2017-01 至 2018-08 分析窗口内识别；
  因此 2017-01 的历史复购客户数为 0，不代表客户在 2017-01 之前从未购买。

该指标适合观察每月活跃客户结构及历史客户回流情况，
应与 03 文件中的全期间真实复购客户占比区分使用。
*/
