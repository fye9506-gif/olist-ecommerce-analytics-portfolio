# Olist E-commerce Data Analytics Portfolio

An end-to-end e-commerce data analysis project using **SQL and Power BI**, focused on sales performance, customer behavior, retention, RFM segmentation, delivery performance, and seller analysis.

## 📊 Interactive Power BI Dashboard

**[View Interactive Dashboard](https://app.powerbi.com/view?r=eyJrIjoiNzdkZDExNTMtYWMxZS00ZTFlLWEyOTMtZDMzOWYzYTM3MjVmIiwidCI6IjI2Y2NmYmI0LTc4MTYtNGY0My1hMjM2LWI2ZmZmYjg0Y2ZjMSIsImMiOjEwfQ%3D%3D&embedImagePlaceholder=true)**

Explore the analysis through six dashboard pages:

### Dashboard Preview

#### 1. Data Source & Methodology

![Data Source & Methodology](powerbi/dashboard_screenshots/01_data_source_methodology.png)

#### 2. Executive Summary

![Executive Summary](powerbi/dashboard_screenshots/02_executive_summary.png)

#### 3. Sales & Categories Analytics

![Sales & Categories Analytics](powerbi/dashboard_screenshots/03_sales_categories.png)

#### 4. Customer Behavior & Retention

![Customer Behavior & Retention](powerbi/dashboard_screenshots/04_customer_behavior_retention.png)

#### 5. RFM Customer Segmentation

![RFM Customer Segmentation](powerbi/dashboard_screenshots/05_rfm_segmentation.png)

#### 6. Seller Performance

![Seller Performance](powerbi/dashboard_screenshots/06_seller_performance.png)

## 1. Project Overview

This project analyzes the Brazilian E-Commerce Public Dataset by Olist to uncover business insights across sales, customers, product categories, delivery operations, and seller performance.

The analysis covers orders from **January 2017 to August 2018** and uses SQL for data preparation and analysis, with Power BI for interactive visualization.

The objective is to translate raw e-commerce data into actionable business insights and demonstrate an end-to-end data analytics workflow.

## 2. Business Objectives

The project addresses the following business questions:

- How did sales performance evolve over time?
- Which product categories contributed most to GMV?
- What proportion of customers made repeat purchases?
- How do customer retention patterns change over time?
- How can customers be segmented by Recency, Frequency, and Monetary value?
- How is delivery delay associated with customer review scores?
- How does seller delivery performance vary across sellers?

## 3. Tools & Technologies

| Tool | Purpose |
|---|---|
| SQL (SQLite) | Data cleaning, transformation, and analysis |
| DBeaver | SQL development and database management |
| Power BI | Data visualization and interactive dashboards |
| DAX | Measures and dashboard calculations |
| GitHub | Version control and project documentation |

## 4. Dataset

**Source:** Brazilian E-Commerce Public Dataset by Olist (Kaggle)

The dataset contains anonymized Brazilian e-commerce transactions and related information, including orders, customers, products, sellers, payments, reviews, and delivery records.

**Analysis Period:** January 2017 – August 2018

Only valid orders are included in the main business analysis. Orders with `canceled` and `unavailable` statuses are excluded.

GMV is defined as:

`GMV = price + freight_value`

## 5. Analytical Scope

### 5.1 Sales Performance Analysis

- Monthly GMV and order trends
- Average Order Value (AOV)
- Year-over-year GMV growth
- Sales performance by product category
- Top-performing product categories

### 5.2 Customer Behavior & Retention

- Unique customer analysis
- One-time vs. repeat customer analysis
- Customer repurchase rate
- Customer GMV contribution
- Cohort-based retention analysis

Repeat purchases are defined based on purchases made on at least two different calendar days. Multiple orders placed on the same day are not treated as repeat purchases.

### 5.3 RFM Customer Segmentation

Customers are segmented using:

- **Recency:** Days since the customer's most recent purchase, measured against September 1, 2018.
- **Frequency:** Number of distinct purchase days.
- **Monetary:** Customer spending.

The segmentation helps identify customer groups with different purchasing behaviors and value profiles.

### 5.4 Delivery & Seller Performance

- Delivery delay distribution
- Relationship between delivery delays and review scores
- Seller-level delivery performance
- Seller delay-rate segmentation
- Average delivery time and review score by seller performance group

Delivery delay is measured by comparing actual delivery dates with estimated delivery dates. Seller-level analysis accounts for seller and order combinations to avoid duplicated order-item records.

## 6. Key Business Insights

### Sales & Customer Insights

- Total GMV reached **R$15.68 million** during the analysis period.
- The dataset contains **94,703 unique customers**.
- Repeat customers accounted for **2.17%** of customers and contributed **4.21%** of total GMV.
- One-time customers represented the majority of the customer base and GMV.

### Delivery & Review Insights

- **93.33%** of rated delivered orders were delivered on time or early.
- Average review scores declined as delivery delays increased.
- Orders delayed by more than seven days had an average review score of **1.70**, compared with **4.29** for on-time or early deliveries.

These findings indicate an association between delivery delays and lower customer satisfaction; they do not establish causation.

### Seller Performance Insights

- Seller delivery performance varies considerably.
- Sellers with zero recorded delivery delays represented **55.20%** of sellers with the analyzed delivery data classification.
- Higher seller delay-rate groups generally had lower average review scores.

## 7. Repository Structure

```text
olist-ecommerce-analytics-portfolio/
│
├── README.md
│
├── sql/
│   ├── 01_data_quality.sql
│   ├── 02_sales_metrics.sql
│   ├── 03_repurchase_rfm.sql
│   ├── 04_cohort.sql
│   ├── 05_delivery_sellers.sql
│   └── scratch.sql
│
├── documentation/
│   ├── README.md
│   ├── data_quality_log.md
│   └── project_summary.md
│
├── powerbi/
│
└── data/
```

## 8. Data Source & License

Dataset: [Brazilian E-Commerce Public Dataset by Olist – Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce)

The original dataset is licensed under **CC BY-NC-SA 4.0**.

This repository contains analytical SQL scripts and project documentation. The original dataset is not redistributed here.

## 9. Project Status

- [x] Data preparation and quality checks
- [x] SQL analysis
- [x] Customer segmentation and retention analysis
- [x] Delivery and seller performance analysis
- [x] Power BI dashboard development
- [x] Project documentation
- [x] GitHub repository setup

---

**Author:** fye9506-gif

**Project Type:** E-commerce Data Analytics | SQL | Power BI
