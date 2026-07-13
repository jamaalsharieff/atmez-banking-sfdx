# Atmez Banking — Complete End-to-End Salesforce Demo

## What This Project Is (Plain English Version)

Imagine you're building a **small online bank in Salesforce**. This project shows you how to do it with zero prior Salesforce experience — every line of code is explained in simple terms, and every design decision is motivated by a real-world banking need.

When you're done, you'll have:
- A working bank where customers can create accounts, deposit/withdraw money, apply for loans, and get cards
- Automatic enforcement of real banking rules (can't withdraw more than you have, loans get approved based on amount)
- A clean admin interface showing all customers, accounts, transactions, and the status of their loans
- Every piece traceable to a GitHub repo so you can version-control it, share it, or hand it off to someone else

## The Story: Why Each Piece Exists

### Part 1: The Data Model (Phase 1 — Already Built)

A bank needs to track **who** has **what**, in a structured way. That's what these 7 objects do:

#### 1. **Branch__c** — "Where is this customer's home branch?"
A physical or virtual location (think "Downtown Financial Center" or "Mobile-Only"). Used to group accounts and staff by geography or channel.
- Fields: Branch_Name, Address, City, Country, Phone

#### 2. **Bank_Customer__c** — "Who are we banking?"
The person or entity opening an account. Stores personal info and their KYC (Know-Your-Customer) verification status — critical in real banking because regulations require us to verify people's identities before letting them bank.
- Fields: First/Last Name, Email, Phone, DOB, National ID (masked), KYC Status (Pending/Verified/Rejected)

#### 3. **Bank_Account__c** — "What account does this customer own?"
A checking, savings, or loan account. The "Balance" field is the most important — it's always being updated as transactions happen.
- Fields: Account Type, Balance, Status (Active/Frozen/Closed), linked to Customer & Branch

#### 4. **Transaction__c** — "Money in or out?"
A single event: deposit, withdrawal, or transfer. Every transaction records what happened, how much, and what the balance was right after. This is the audit trail — banks are required to keep perfect records of every penny.
- Fields: Type (Deposit/Withdrawal/Transfer In/Transfer Out), Amount, Balance_After (snapshot of balance right after this transaction), Timestamp, linked Account

#### 5. **Loan__c** — "Did they ask us for a loan?"
A loan application and its status: Applied → Under Review → Approved/Rejected → Disbursed. The system auto-approves small loans (under $10,000) and routes big ones for manual review.
- Fields: Loan Type, Principal Amount, Interest Rate, Term, Status, linked to Customer

#### 6. **Card__c** — "What debit/credit cards do they have?"
Represents a physical or virtual card issued to an account. In a real system this would track PIN resets, fraud alerts, spending limits, etc. Here it's simplified to tracking the basics.
- Fields: Card Number (masked for security), Type (Debit/Credit), Expiry Date, Status, linked to Account

#### 7. **Beneficiary__c** — "Who can they send money to?"
Pre-saved transfer destinations. Instead of entering a recipient's account number every time, customers save beneficiaries ("Send money to my Mom's account with one click").
- Fields: Beneficiary Name, Account Number, Nickname, linked to Customer

### Part 2: The Automation (Phase 2 — Triggers & Flows)

Having data without rules is like a bank with no tellers — money gets stuck. Here's what enforces real banking behavior:

#### **Transaction Trigger** — "Move the money"
**File:** `force-app/main/default/classes/TransactionTriggerHandler.cls`

**What it does:**
Every time a new Transaction record is created (someone deposits, withdraws, or transfers), this Apex code:

1. **Checks if it's allowed** (Before-Insert):
   - Is the account linked to a real Bank_Account? (No blank accounts)
   - For Withdrawals/Transfer Outs: does the account have enough money? If not, REJECT with a clear error.
   - For Deposits/Transfer Ins: just accept (you can always deposit).

2. **Calculates the new balance** (still Before-Insert):
   - Takes the account's current balance
   - Adds (deposit/transfer in) or subtracts (withdrawal/transfer out) the transaction amount
   - Records this in the transaction's `Balance_After__c` field — a permanent snapshot

3. **Updates the account balance** (After-Insert):
   - Takes the calculated balance and actually updates the Bank_Account__c record
   - For transfers, also updates the destination account (the money had to come from somewhere and go somewhere)

**Why it matters:**
This is what makes the bank work. Without it, balances would never update, transfers would go one-way only, and nobody would know if an account was overdrawn.

**Code style:** Every single line has a comment explaining what it does, written for someone who's never programmed before.

#### **Loan Approval Flow** — "Is this loan approved?"
**File:** `force-app/main/default/flows/Loan_Approval_Routing.flow-meta.xml`

**What it does:**
Salesforce Flows are visual "if-then" logic builders. This one runs **before** a Loan record is saved:
- If the Principal Amount < $10,000 → automatically set Status to "Approved"
- If the Principal Amount ≥ $10,000 → set Status to "Under Review" (a real person will look at it)

**Why it matters:**
In a real bank, auto-approving small loans is fast and profitable. Big loans need human judgment because the risk is higher. This automates the fast path and flags exceptions for the slow path.

## How to Use This Project

### Prerequisites
- A fresh Salesforce Developer Edition org (free signup at developer.salesforce.com/signup)
- Salesforce CLI installed (`sf` command) — see https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.pdf
- Git installed (for version control)
- A GitHub account and an empty `atmez-banking-sfdx` repo

### Deploy Steps (Copy-Paste These)

```bash
cd ~/Downloads/atmez-banking-sfdx

sf org login web --alias AtmezBankingOrg --set-default

sf project deploy start --source-dir force-app --target-org AtmezBankingOrg --test-level RunLocalTests

sf org assign permset --name Atmez_Banking_Access --target-org AtmezBankingOrg

sf data import tree --plan data/data-plan.json --target-org AtmezBankingOrg

sf org open --target-org AtmezBankingOrg
```

### In Salesforce UI

1. **App Launcher** (9-dot grid icon, top-left) → search "Atmez Banking"
2. You should see a full banking app with 7 tabs: Bank Customers, Bank Accounts, Transactions, Loans, Cards, Beneficiaries, Branches
3. Click **Bank Customers** → see Alicia, Brian, Carla (sample data)
4. Click one → see their linked accounts, transactions, loans
5. Click **Transactions** → try creating a new one:
   - Pick an account
   - Type: Deposit
   - Amount: 100
   - Save → watch the account balance go up automatically (that's the trigger working)
6. Try creating a Withdrawal for more than the balance — it gets rejected (overdraft prevention)
7. Try creating a Loan:
   - Principal: 5,000 (gets auto-approved)
   - Principal: 50,000 (goes to "Under Review" for human approval)

### Push to GitHub

```bash
cd ~/Downloads/atmez-banking-sfdx

git remote add origin https://github.com/mjamalsharief-sudo/atmez-banking-sfdx.git
git branch -M main
git push -u origin main
```

## Project Structure (File Map)

```
atmez-banking-sfdx/
├── README.md                          ← You are here
├── sfdx-project.json                  ← Salesforce project config
├── force-app/main/default/
│   ├── objects/                       ← Data models (7 custom objects)
│   │   ├── Bank_Customer__c/
│   │   ├── Bank_Account__c/
│   │   ├── Transaction__c/
│   │   ├── Loan__c/
│   │   ├── Card__c/
│   │   ├── Beneficiary__c/
│   │   └── Branch__c/
│   ├── triggers/                      ← Code that runs automatically
│   │   ├── TransactionTrigger.trigger
│   │   └── TransactionTriggerHandler.cls ← READ THIS (heavily commented!)
│   ├── classes/                       ← Apex code & tests
│   │   ├── TransactionTriggerHandler.cls
│   │   ├── TransactionTriggerHandlerTest.cls
│   ├── flows/                         ← Visual automation (Loan approval)
│   │   └── Loan_Approval_Routing.flow-meta.xml
│   ├── tabs/                          ← UI entry points (one per object)
│   ├── applications/                  ← The "Atmez Banking" app
│   └── permissionsets/                ← Access control (who can see/do what)
├── data/                              ← Sample data to load
│   ├── data-plan.json                 (orchestration file)
│   ├── Branch__c.json
│   ├── Bank_Customer__c.json
│   ├── Bank_Account__c.json
│   ├── Transaction__c.json
│   ├── Loan__c.json
│   ├── Card__c.json
│   └── Beneficiary__c.json
└── scripts/soql/                      ← Optional: SOQL queries for reporting
```

## Key Concepts Explained (For Non-Salesforce People)

### What's "Apex"?
It's JavaScript-like code that runs inside Salesforce. We use it for complex logic that can't be done with simple form rules. The Transaction trigger is Apex.

### What's a "Trigger"?
A trigger is code that automatically runs when a record (database row) is created, updated, or deleted. It's how the bank "reacts" when someone creates a transaction — the trigger fires, does the math, and updates the balance.

### What's a "Flow"?
A Flow is visual automation — "if this, then that" logic. No coding needed (we created it via XML, but Salesforce users can build flows via a point-and-click interface). The Loan Approval Flow is one.

### What's a "Permission Set"?
A rulebook saying "this user can see/edit these 7 objects." Without it, even a database admin couldn't access the banking objects. It's the access-control layer.

### What's "Bulkification"?
Real Salesforce deployments handle thousands of records at once (batch imports, API integrations). Our Transaction Trigger code is written to handle 1 or 1,000 transactions in a batch correctly — that's "bulkified" code. It makes a single database query for all accounts needed, not one query per transaction.

## Testing What You Built

### Test 1: Try a Deposit
1. Go to **Transactions** tab
2. Click **New**
3. Bank Account: pick "Alicia Turner — Checking"
4. Transaction Type: "Deposit"
5. Amount: 500
6. Click **Save**

**Expected result:** Transaction saves, Balance_After shows the new amount. Go back to **Bank Accounts**, click Alicia's Checking account, and the balance is updated.

### Test 2: Try an Overdraft (Should Fail)
1. Same as above, but Amount: 99999
2. Click **Save**

**Expected result:** Error: "Insufficient balance..."

### Test 3: Auto-Approve a Loan
1. Go to **Loans** tab
2. Click **New**
3. Loan Type: "Personal"
4. Principal Amount: 5000
5. Interest Rate: 5.0
6. Term (Months): 24
7. Click **Save**

**Expected result:** Status automatically becomes "Approved" (because $5,000 < $10,000 threshold).

### Test 4: Route a Loan for Manual Review
1. Same as Test 3, but Principal Amount: 50000

**Expected result:** Status automatically becomes "Under Review" (because $50,000 >= $10,000 threshold).

## What's NOT Included (Yet)

This is a demo. A real banking system would also have:
- A customer-facing website/app (we have just the admin back-office here)
- Fraud detection and limits
- Interest accrual (loans that generate interest over time)
- Payment scheduling (auto-pay loans on a schedule)
- API integrations with real payment processors (Stripe, ACH, etc.)
- Regulatory reporting
- Advanced audit logging beyond Salesforce's standard logs

These are Phase 3+ projects.

## How to Modify This for Your Use Case

### Want to auto-approve bigger loans?
Open `force-app/main/default/flows/Loan_Approval_Routing.flow-meta.xml` and change `10000.0` to whatever threshold you like (e.g. `50000.0`).

### Want to add a new field to customers?
1. Open `force-app/main/default/objects/Bank_Customer__c/fields/`
2. Add a new `.field-meta.xml` file (copy an existing one and change the values)
3. Redeploy: `sf project deploy start --source-dir force-app --target-org AtmezBankingOrg`

### Want to reject a transaction for a reason OTHER than insufficient balance?
Add a new condition in `TransactionTriggerHandler.validateAndCalculateBalance()` method.

## Troubleshooting

### Deploy fails with "Duplicate PermissionSetAssignment"
Harmless — you already assigned the permission set in a prior deploy. Just re-run the same commands.

### Transaction created but balance didn't update
1. Check that the transaction has a Bank_Account linked
2. Check that the account's Status is "Active" (not Closed or Frozen)
3. Check that the transaction's Transaction_Type is one of: Deposit, Withdrawal, Transfer In, Transfer Out

### Can't see the Atmez Banking app
1. Go to **Setup** (gear icon) → Quick Find → "Apps"
2. Look for "Atmez Banking"
3. Click it and set it as your default app

## Next Phases

Phase 3 ideas:
- **Teller Console LWC** — a component for staff to quickly manage customers
- **E-commerce integration** — connect this banking system to a product catalog
- **Supabase sync** — make customer data available to an external web app in real-time
- **Copado CI/CD** — automate deployments across Dev → QA → Prod environments

Built with ❤️ to show that you DON'T need years of Salesforce experience to build something real.
