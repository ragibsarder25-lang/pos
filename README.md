# PharmaCare BD — Offline-First Pharmacy Management System (Flutter)

A complete, mobile-first Pharmacy POS, Inventory & Accounting system built for Bangladesh pharmacies.

## Core Capabilities
- **Offline-First SQLite + Online Sync Queue**: Operates 100% offline with automatic/manual background sync when connectivity returns (`connectivity_plus` + REST queue).
- **Centralized Bangladesh Medicine Catalog**: Pre-seeded common BD brands (Napa, Seclo, Sergel, Monas, Maxpro, Azithrocin, Orsaline-N, etc.) with generics, strengths, manufacturers, EAN-13 barcodes, and unit conversions (`Box -> Strip -> Tab/Pcs`).
- **Batch & Expiry Tracking with FEFO**: Automatic First-Expired-First-Out deduction across multiple batches, expiry alerts (Expired / 30d / 90d), and low-stock monitoring.
- **Real-Cost Accounting with Free Goods**: Calculates effective cost per tablet/piece when suppliers provide bonus/free strips or boxes (`Total Paid / (Paid + Free) Units`), locking exact COGS on every sale.
- **POS with "Fill Me Up" Budget Mode**: Fits single or multiple medicines into a customer's fixed BDT budget (`৳`) using Balanced or Priority allocation based on live FEFO stock.
- **Barcode Scanning**: Camera barcode scanning via `mobile_scanner` with torch toggle & manual entry fallback.
- **Customer & Supplier Khata + Partial Payments + Returns**: Due tracking, partial payments, sales returns (restoring original FEFO batch), purchase returns, item/bill discounts.
- **Financial Reports & Employee Records**: P&L, Real-Cost COGS, Gross & Net Profit, Expenses, Staff Attendance & Salary payouts.
- **Multi-Branch Owner Dashboard & Subscription**: Branch-wise analytics and automated subscription calculation (**৳300/month for 1 branch + ৳100/month per extra branch**).

## Build APK via GitHub Actions (No Local Flutter Required)
1. Push all files to a GitHub repository (`main` or `master` branch).
2. Open the **Actions** tab in GitHub.
3. Wait for **Build PharmaCare BD Flutter APK** to finish (or click **Run workflow**).
4. Download **`pharmacare-bd-release-apk`** from the workflow run Artifacts and install `app-release.apk` on Android.
