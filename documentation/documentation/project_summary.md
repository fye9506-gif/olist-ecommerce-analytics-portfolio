# Olist E-commerce Analytics — Key Findings

**Analysis period:** January 2017 – August 2018  
**Data source:** Brazilian E-Commerce Public Dataset by Olist (Kaggle)  
**Tools:** SQL (SQLite / DBeaver) and Power BI

## Executive Summary

### 1. Sales Growth and Momentum

The sales analysis indicates that GMV growth was primarily associated with changes in order volume, while monthly AOV fluctuated within a comparatively narrower range. The historical analysis showed a strong expansion phase during 2017, followed by slower month-to-month momentum in 2018.

The relationship should be interpreted through the combined movement of GMV, order volume, and AOV rather than GMV alone. A rise in order volume does not necessarily translate into higher GMV when AOV declines.

**Interpretation:** Order acquisition and order value both matter. The later-period slowdown suggests that the earlier growth pace was not sustained throughout the full observation window.

### 2. Customer Repurchase and Retention

After excluding same-day split orders from the repeat-purchase definition, the final customer analysis identifies:

| Metric | Result |
|---|---:|
| Total Customers | 94,703 |
| One-time Customers | 92,650 |
| Repeat Customers | 2,053 |
| Customer Repurchase Rate | 2.17% |
| One-time Customers GMV | R$15,023,707.08 |
| Repeat Customers GMV | R$659,999.66 |
| One-time Customers GMV Contribution | 95.79% |
| Repeat Customers GMV Contribution | 4.21% |

A Repeat Customer is a customer who purchased on at least two distinct calendar days during the analysis period. Multiple orders placed on the same calendar day are not treated as repeat purchasing.

The cohort retention analysis provides a complementary view of customer activity after the first purchase. Cohort retention follows customers by tenure since their first purchase, while monthly historical repeat-customer metrics count customers purchasing in a month who had purchased on an earlier calendar day. These measures are related but not interchangeable.

**Interpretation:** Repeat purchasing is limited within the observed period. This makes customer re-engagement and second-purchase conversion important areas for further investigation. The results describe observed behavior in this dataset and do not, by themselves, establish why customers did not return.

### 3. RFM Customer Segmentation

RFM segmentation groups customers according to:

- **Recency:** Days since the customer's most recent purchase, using 2018-09-01 as the reference date.
- **Frequency:** Number of distinct purchase days, not the number of orders.
- **Monetary:** Customer GMV, calculated as product price plus freight value.

The segmentation helps distinguish customers by purchase recency, repeat behavior, and monetary contribution. Customers with high Monetary scores but low Frequency can be considered potential repeat-conversion opportunities.

**Interpretation:** RFM is a prioritization framework, not proof that a customer will respond to a retention campaign. Segment-level customer shares and GMV contributions should be quoted from the final RFM output table. Earlier draft figures that have not been re-confirmed against the final exported RFM result are not reported here.

### 4. Delivery Performance and Review Scores

The final order-level delivery analysis includes 95,560 delivered orders with valid actual and estimated delivery dates and an associated review score.

| Delivery bucket | Orders | Share | Average order review score |
|---|---:|---:|---:|
| On time / Early | 89,182 | 93.33% | 4.29 |
| Delayed 1–3 days | 1,851 | 1.94% | 3.29 |
| Delayed 4–7 days | 1,748 | 1.83% | 2.11 |
| Delayed more than 7 days | 2,779 | 2.91% | 1.70 |

The average review score declines across the longer delay buckets in this analysis. This is an observed association; it should not be described as proof that delivery delay is the sole cause of lower customer ratings. Other aspects of the order and service experience may also influence reviews.

The delay-bucket percentages sum to approximately 100% (rounding may produce a 0.01 percentage-point difference).

### 5. Seller Delivery Performance

Seller-level delivery performance is calculated at seller–order grain to avoid weighting an order multiple times because it contains multiple item rows. Seller delay rates use delivered orders with valid actual and estimated delivery dates. **No minimum delivered-order threshold is applied:** all sellers with valid delivery observations are included, regardless of their number of valid delivered orders. Sellers without valid delivery observations are kept in a separate group.

| Seller delay-rate group | Sellers | Share of all sellers | Average order review score |
|---|---:|---:|---:|
| Zero Delay (0%) | 1,672 | 55.20% | 4.34 |
| Low Delay (>0%–5%) | 296 | 9.77% | 4.26 |
| Moderate Delay (>5%–10%) | 399 | 13.17% | 4.16 |
| High Delay (>10%) | 578 | 19.08% | 3.65 |
| No valid delivery data | 84 | 2.77% | Not available |
| **Total** | **3,029** | **99.99%*** | — |

*The total percentage is 99.99% because of rounding.*

**Interpretation:** More than half of the sellers (55.20%) recorded a 0% delivery delay rate during the observation period. Average review scores decrease across the delay-rate groups, from 4.34 for zero-delay sellers to 3.65 for sellers with delay rates above 10%. This indicates an association between seller delivery performance and customer ratings in the analyzed data, not proof of causation.

Because no minimum order-volume threshold is applied, seller delay rates based on a small number of deliveries may be more sensitive to individual orders. The full seller population is retained to describe the overall distribution; individual seller rates should be interpreted with their valid delivered-order counts in mind.

## Overall Takeaways

1. **Sales:** Evaluate GMV together with order volume and AOV to understand the source of growth and slowdown.
2. **Customers:** The observed repeat-customer rate is 2.17% when repeat purchasing is defined using distinct purchase days.
3. **Retention:** Cohort retention and monthly historical repeat-customer metrics offer complementary views and should not be treated as interchangeable.
4. **RFM:** Use Recency, distinct purchase-day Frequency, and Monetary value to identify customer groups for differentiated engagement.
5. **Delivery and sellers:** Longer delivery delays are associated with lower average review scores. Seller-level delay groups provide a way to compare delivery performance and customer ratings across the full seller population.

## Methodology and Scope Notes

- GMV = `price + freight_value`.
- Valid orders exclude `canceled` and `unavailable` statuses unless a specific analysis defines a narrower population.
- Customer-level analyses use `customer_unique_id`.
- Customer behavior analyses include valid orders with order-item detail.
- Repeat Customers must have purchases on at least two distinct calendar days; same-day split orders do not qualify.
- RFM Frequency is the number of distinct purchase days.
- RFM Recency reference date: 2018-09-01.
- Order review score is first averaged at `order_id` level when an order has multiple review records.
- Delivery delay = actual delivery date minus estimated delivery date; positive values indicate late delivery.
- Seller delay rate = delayed valid delivered orders / all valid delivered orders for that seller.
- Seller delivery analysis applies no minimum valid delivered-order threshold.
- Seller delay-rate groups: 0%; >0%–5%; >5%–10%; >10%; and no valid delivery data.

## Data Source and Disclaimer

**Source:** Brazilian E-Commerce Public Dataset by Olist (Kaggle).  
**License:** Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0).

This is an independent analytical project for educational and portfolio purposes. It is not affiliated with, sponsored by, or endorsed by Olist.
