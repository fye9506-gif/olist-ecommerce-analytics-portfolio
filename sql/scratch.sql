/* =====================================================================
   scratch.sql
   用途：保留 SQL 学习、调试和探索过程中的错误示例与修正说明。
   本文件不是正式交付查询，不应整份执行；其中包含不完整 SQL 片段。
   正式分析查询见 01_data_quality_final.sql 至 05_delivery_sellers_zero_delay_final.sql。
   
   -- Exploratory SQL Queries
-- This file contains intermediate queries used during data exploration,
-- validation, and analysis development.
-- Final analytical queries are organized in separate numbered SQL files.
   ===================================================================== */


/* =====================================================================
   一、全项目最终口径速查（2026-12）
   =====================================================================

   分析窗口：
   - 2017-01 至 2018-08（含首尾月份）。

   有效订单：
   - 排除 order_status = 'canceled'、'unavailable'。
   - 按具体分析再增加商品明细、delivered、有效配送日期或评论记录条件。

   GMV：
   - GMV = price + freight_value。

   Customer：
   - 客户唯一标识为 customer_unique_id。
   - 复购、留存、RFM 均按 customer_unique_id 统计。
   - 真实 Repeat Customer：分析窗口内至少有两个不同购买自然日。
   - 同一自然日的多笔订单只算一个购买日，不构成真实复购。
   - RFM Frequency = 不同购买自然日数量，不是订单数。

   最终客户指标：
   - Total Customers = 94,703
   - One-time Customers = 92,650 (97.83%)
   - Repeat Customers = 2,053 (2.17%)
   - One-time Customers GMV = R$15,023,707.08 (95.79%)
   - Repeat Customers GMV = R$659,999.66 (4.21%)
   - Total Customer GMV = R$15,683,706.74

   配送与评分：
   - 订单评分先按 order_id 聚合，避免一单多评重复计数。
   - 配送延迟 = actual delivered date - estimated delivery date。
   - 配送分析只纳入 delivered 且实际、预计送达日期均有效的订单。
   - 空字符串日期需使用 NULLIF(TRIM(date_field), '') 处理。

   卖家配送最终口径：
   - 不设置最低有效配送订单量门槛；所有有有效配送记录的卖家均参与分组。
   - 延迟率 = 延迟配送订单数 / 有效配送订单数。
   - Zero Delay：delayed_rate_pct = 0。
   - Low Delay：0 < delayed_rate_pct <= 5。
   - Moderate Delay：5 < delayed_rate_pct <= 10。
   - High Delay：delayed_rate_pct > 10。
   - No Valid Delivery Data：没有有效配送订单，延迟率为 NULL。
   - 卖家占比的分母为全部卖家（包括无有效配送数据的卖家）。
   - 订单评分先按 order_id 聚合；卖家平均评分按卖家-订单粒度计算。

   最终卖家分组结果（2026-12-02 本地 SQL 输出）：
   - Zero Delay: 1,672 sellers (55.20%), avg score 4.34
   - Low Delay: 296 sellers (9.77%), avg score 4.26
   - Moderate Delay: 399 sellers (13.17%), avg score 4.16
   - High Delay: 578 sellers (19.08%), avg score 3.65
   - No Valid Delivery Data: 84 sellers (2.77%), avg score NULL
   - Total: 3,029 sellers; displayed percentages sum to 99.99% due to rounding.

   10-order threshold was tested as an exploratory comparison only.
   It is NOT part of the final methodology and must not be applied to the final
   seller distribution or Dashboard.

   ===================================================================== */


/* =====================================================================
   二、历史调试记录：数据质量检查
   ===================================================================== */

-- review_id 重复行的具体示例（用于检查同一 review_id 对应多条订单记录的情况）。
SELECT *
FROM order_reviews
WHERE review_id = '00130cbe1f9d422698c812ed8ded1919';

SELECT
    review_id,
    COUNT(*) AS cnt
FROM order_reviews
GROUP BY review_id
HAVING COUNT(*) > 1;


/* =====================================================================
   三、历史错误示例：销售指标
   ===================================================================== */

-- [错误版本] 状态拼写错误：数据中的状态是 'canceled'，不是 'cancelled'。
-- 该错误会导致 canceled 订单未被正确排除。
WITH t1 AS (
    SELECT
        o.order_id,
        o.order_status,
        oi.price + oi.freight_value AS gmv,
        STRFTIME('%Y-%m', o.order_purchase_timestamp) AS purchase_month
    FROM orders o
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
)
SELECT
    purchase_month,
    SUM(gmv) AS monthly_gmv,
    COUNT(DISTINCT order_id) AS cnt_orders
FROM t1
WHERE order_status NOT IN ('cancelled', 'unavailable')
  AND purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY purchase_month;

-- [正确写法] 使用真实状态值。
-- WHERE order_status NOT IN ('canceled', 'unavailable')

-- [错误思路] 整数除法可能先截断小数部分。
-- [正确写法] 让 100.0 在除法中参与运算，并使用 NULLIF 防止除数为 0。
-- ROUND(100.0 * (current_value - previous_value) / NULLIF(previous_value, 0), 2)

-- [SQLite 兼容性] SQLite 不支持 MySQL 的 LEFT()/RIGHT() 函数。
-- YYYY-MM 文本取年份：SUBSTR(purchase_month, 1, 4)
-- YYYY-MM 文本取月份：SUBSTR(purchase_month, 6, 2)

-- [类型一致] 文本月份与文本比较：
-- STRFTIME('%m', full_date) BETWEEN '01' AND '08'

-- [日期格式] STRFTIME 应用于可识别的完整日期/时间值；
-- 已经是 YYYY-MM 的月份文本，可用 SUBSTR(purchase_month, 1, 4) 取年份。


/* =====================================================================
   四、历史错误示例：复购与 RFM
   ===================================================================== */

-- [错误版本] 按订单数量计算 Frequency，会把同日拆单误认为复购。
-- 最终口径应先按 customer_unique_id + DATE(order_purchase_timestamp)
-- 去重，再 COUNT(DISTINCT purchase_date)。

-- [错误版本] 聚合客户指标时漏掉 GROUP BY customer_unique_id。
-- 正确做法：每个客户单独聚合。
-- GROUP BY customer_unique_id

-- [错误版本] RFM 的 GMV 总占比窗口函数增加 ORDER BY，
-- 可能得到累计占比而非全体客户 GMV 占比。
-- [正确写法] 总体占比的分母使用 SUM(SUM(customer_gmv)) OVER ()，
-- 不添加 ORDER BY。

-- [错误版本] 直接用带时分秒的 julianday 差值分桶，
-- 可能出现小数天数，导致区间边界处理不一致。
-- [正确写法] 先将购买时间转换为 DATE，再计算日期差：
-- JULIANDAY(DATE(second_purchase_timestamp))
--   - JULIANDAY(DATE(first_purchase_timestamp))

-- [最终复购间隔分桶]
-- 1–30 days、31–90 days、91–180 days、>180 days。
-- day 0 不属于真实复购间隔。


/* =====================================================================
   五、历史错误示例：配送延迟与评分
   ===================================================================== */

-- [错误版本] STRFTIME 漏掉格式参数。
-- 正确写法：STRFTIME('%Y-%m', order_purchase_timestamp)

-- [错误版本] SQL 不支持数学表达式形式的连续比较 1 < x < 3。
-- 正确写法：WHEN delayed_days BETWEEN 1 AND 3 THEN ...

-- [连接与筛选] JOIN ... ON 放连接键；分析范围、状态和日期有效性
-- 等筛选条件放 WHERE，便于阅读并避免 LEFT JOIN 语义被改变。

-- [空字符串处理] IS NOT NULL 无法排除 ''。
-- 正确写法：
-- NULLIF(TRIM(order_delivered_customer_date), '') IS NOT NULL
-- NULLIF(TRIM(order_estimated_delivery_date), '') IS NOT NULL


/* =====================================================================
   六、维护说明
   =====================================================================

   1. 本文件中的错误 SQL 仅用于解释历史问题，不是可执行的正式查询。
   2. 更新 Dashboard 指标时，先运行对应正式 SQL，再更新结论数字。
   3. 不要把原始数据全量检查数字与分析窗口内、有商品明细的结果混用。
   4. 对没有 SQL 输出支持的结论，使用定性描述或标注待验证，不要猜测。
   5. 对配送延迟与评分，只描述关联关系，不将相关性直接表述为因果关系。
   6. 卖家分析最终不设置 10 单门槛；不要把门槛测试版的分组数量
      写入最终 Dashboard、Summary 或项目文档。

   ===================================================================== */
