/**
 * ============================================================================
 * TransactionTriggerHandler
 * ============================================================================
 * PLAIN-ENGLISH SUMMARY:
 * This is the "brain" behind every bank transaction. Whenever someone deposits,
 * withdraws, or transfers money in the demo bank, this file is what actually
 * moves the money — it does the math, refuses to let an account go negative,
 * and updates the account balance so it's always accurate.
 *
 * It has two jobs, matching the two moments Salesforce lets us intervene when
 * a new Transaction record is being saved:
 *
 * JOB 1 (runs BEFORE the transaction is saved): "Is this transaction allowed,
 *        and what will the balance be afterward?"
 * JOB 2 (runs AFTER the transaction is saved): "Now go update the actual
 *        account balance to match."
 *
 * Why two separate jobs instead of one? Because Salesforce processes many
 * records at once in "batches" (e.g. if 50 transactions get imported at the
 * same time). Splitting the work this way keeps the math correct even when
 * many transactions for the same account happen in the same batch — it's a
 * safety pattern called "bulkification."
 * ============================================================================
 */
public with sharing class TransactionTriggerHandler {

    /**
     * JOB 1: Check every incoming transaction is affordable, and calculate
     * what the account balance will be right after it happens.
     *
     * @param newTransactions  the list of Transaction__c records someone is
     *                         trying to save (could be 1, could be 1,000)
     */
    public static void validateAndCalculateBalance(List<Transaction__c> newTransactions) {

        // STEP 1: Collect the ID of every bank account these transactions
        // touch, into a "Set" (a list with no duplicates). We do this first
        // so we can fetch ALL the accounts we need in a single database
        // query below, instead of querying once per transaction (which would
        // be slow and could hit Salesforce's usage limits).
        Set<Id> accountIds = new Set<Id>();
        for (Transaction__c t : newTransactions) {
            if (t.Bank_Account__c != null) {
                accountIds.add(t.Bank_Account__c);
            }
        }

        // STEP 2: Fetch the current balance of every one of those accounts,
        // in one query, and store the results in a "Map" — think of a Map
        // like a phone book: you look up an Account ID and instantly get
        // that account's data back.
        Map<Id, Bank_Account__c> accounts = new Map<Id, Bank_Account__c>(
            [SELECT Id, Balance__c FROM Bank_Account__c WHERE Id IN :accountIds]
        );

        // STEP 3: Build a "running balance" tracker for each account, starting
        // from its current real balance. As we process each transaction below,
        // we update this tracker in memory (not yet saved to Salesforce) —
        // this is what lets two transactions against the SAME account in the
        // SAME batch stack correctly (e.g. two withdrawals in a row both get
        // checked against the balance AFTER the first one, not the original).
        Map<Id, Decimal> runningBalances = new Map<Id, Decimal>();
        for (Id acctId : accounts.keySet()) {
            Decimal startBalance = accounts.get(acctId).Balance__c;
            // If the account has never had a balance set, treat it as zero
            // rather than crashing on a blank value.
            runningBalances.put(acctId, startBalance == null ? 0 : startBalance);
        }

        // STEP 4: Go through every transaction one at a time and apply it.
        for (Transaction__c t : newTransactions) {

            // Skip any transaction that isn't linked to a real account we
            // fetched above (shouldn't normally happen, but protects against
            // bad data).
            if (t.Bank_Account__c == null || !runningBalances.containsKey(t.Bank_Account__c)) {
                continue;
            }

            // Look up where this account's running balance currently stands.
            Decimal current = runningBalances.get(t.Bank_Account__c);

            // Treat a blank Amount as zero rather than causing a math error.
            Decimal amount = t.Amount__c == null ? 0 : t.Amount__c;

            // Money OUT of the account: Withdrawals and Transfer Outs.
            if (t.Transaction_Type__c == 'Withdrawal' || t.Transaction_Type__c == 'Transfer Out') {

                // THE OVERDRAFT CHECK: if someone tries to take out more
                // money than is available, reject just this one transaction
                // with a clear error message, and move on to the next one
                // (this doesn't stop other valid transactions in the same
                // batch from succeeding).
                if (amount > current) {
                    t.addError(
                        'Insufficient balance: this ' + t.Transaction_Type__c +
                        ' of ' + amount + ' exceeds the available balance of ' + current + '.'
                    );
                    continue;
                }
                current -= amount;

            // Money IN to the account: Deposits and Transfer Ins.
            } else if (t.Transaction_Type__c == 'Deposit' || t.Transaction_Type__c == 'Transfer In') {
                current += amount;
            }

            // Record the resulting balance directly on this transaction, so
            // anyone looking at the transaction later can see exactly what
            // the account balance was right after it happened (a permanent,
            // auditable snapshot — this is standard practice in real banking
            // systems).
            t.Balance_After__c = current;

            // Update our in-memory tracker so the NEXT transaction for this
            // same account (if any, in this same batch) sees the updated
            // balance rather than the original one.
            runningBalances.put(t.Bank_Account__c, current);

            // If nobody supplied a timestamp, stamp it with right now.
            if (t.Timestamp__c == null) {
                t.Timestamp__c = DateTime.now();
            }
        }
    }

    /**
     * JOB 2: Now that the transactions have actually been saved successfully,
     * go update the real Bank_Account__c balance to match what we calculated
     * above. This also handles the "other side" of a transfer — when money
     * moves OUT of one account, this credits it INTO the destination account.
     *
     * @param newTransactions  the transactions that were just saved
     */
    public static void updateAccountBalances(List<Transaction__c> newTransactions) {

        // A phone-book (Map) of "this account ID should end up with this
        // final balance." We build this up below, then apply it all at once.
        Map<Id, Decimal> balanceByAccount = new Map<Id, Decimal>();

        // For every transaction that has a calculated Balance_After__c
        // (set in Job 1 above), record that as the new balance for its
        // account.
        for (Transaction__c t : newTransactions) {
            if (t.Bank_Account__c != null && t.Balance_After__c != null) {
                balanceByAccount.put(t.Bank_Account__c, t.Balance_After__c);
            }
        }

        // Now handle the RECEIVING side of a transfer. A "Transfer Out"
        // transaction has a Related_Account__c field pointing to the account
        // that should receive the money. Collect those destination account
        // IDs first.
        Set<Id> relatedAccountIds = new Set<Id>();
        for (Transaction__c t : newTransactions) {
            if (t.Related_Account__c != null && t.Transaction_Type__c == 'Transfer Out') {
                relatedAccountIds.add(t.Related_Account__c);
            }
        }

        // Only do this extra work if there's actually at least one transfer
        // in this batch.
        if (!relatedAccountIds.isEmpty()) {

            // Fetch the current balance of every destination account, again
            // in a single query for efficiency.
            Map<Id, Bank_Account__c> relatedAccounts = new Map<Id, Bank_Account__c>(
                [SELECT Id, Balance__c FROM Bank_Account__c WHERE Id IN :relatedAccountIds]
            );

            // Credit each destination account with the transferred amount.
            for (Transaction__c t : newTransactions) {
                if (t.Related_Account__c != null && t.Transaction_Type__c == 'Transfer Out') {
                    Bank_Account__c relatedAcct = relatedAccounts.get(t.Related_Account__c);
                    if (relatedAcct != null) {

                        // If this destination account is ALSO getting updated
                        // by another transaction in this same batch, start
                        // from that already-planned new balance rather than
                        // its original one — otherwise we'd overwrite and
                        // lose an earlier credit.
                        Decimal baseBalance = balanceByAccount.containsKey(t.Related_Account__c)
                            ? balanceByAccount.get(t.Related_Account__c)
                            : (relatedAcct.Balance__c == null ? 0 : relatedAcct.Balance__c);

                        Decimal amount = t.Amount__c == null ? 0 : t.Amount__c;
                        balanceByAccount.put(t.Related_Account__c, baseBalance + amount);
                    }
                }
            }
        }

        // If nothing needs updating, stop here — no need to make an empty
        // database call.
        if (balanceByAccount.isEmpty()) {
            return;
        }

        // Build the actual list of account records to save, and save them
        // all in one single database operation (again, for efficiency and
        // to respect Salesforce's per-transaction limits).
        List<Bank_Account__c> accountsToUpdate = new List<Bank_Account__c>();
        for (Id acctId : balanceByAccount.keySet()) {
            accountsToUpdate.add(new Bank_Account__c(Id = acctId, Balance__c = balanceByAccount.get(acctId)));
        }
        update accountsToUpdate;
    }
}
