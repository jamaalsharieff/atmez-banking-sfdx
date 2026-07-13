trigger TransactionTrigger on Transaction__c (before insert, after insert) {
    if (Trigger.isBefore && Trigger.isInsert) {
        TransactionTriggerHandler.validateAndCalculateBalance(Trigger.new);
    }
    if (Trigger.isAfter && Trigger.isInsert) {
        TransactionTriggerHandler.updateAccountBalances(Trigger.new);
    }
}
