@isTest
private class TransactionTriggerHandlerTest {

    @testSetup
    static void setup() {
        Branch__c branch = new Branch__c(Branch_Name__c = 'Test Branch', City__c = 'Testville', Country__c = 'United States');
        insert branch;

        Bank_Customer__c cust = new Bank_Customer__c(First_Name__c = 'Test', Last_Name__c = 'Customer', KYC_Status__c = 'Verified');
        insert cust;

        Bank_Account__c acct1 = new Bank_Account__c(Account_Type__c = 'Checking', Balance__c = 1000, Status__c = 'Active', Bank_Customer__c = cust.Id, Branch__c = branch.Id);
        Bank_Account__c acct2 = new Bank_Account__c(Account_Type__c = 'Savings', Balance__c = 500, Status__c = 'Active', Bank_Customer__c = cust.Id, Branch__c = branch.Id);
        insert new List<Bank_Account__c>{ acct1, acct2 };
    }

    @isTest
    static void testDepositIncreasesBalance() {
        Bank_Account__c acct = [SELECT Id, Balance__c FROM Bank_Account__c WHERE Account_Type__c = 'Checking' LIMIT 1];

        Test.startTest();
        insert new Transaction__c(
            Transaction_Type__c = 'Deposit',
            Amount__c = 200,
            Bank_Account__c = acct.Id
        );
        Test.stopTest();

        Bank_Account__c updated = [SELECT Balance__c FROM Bank_Account__c WHERE Id = :acct.Id];
        System.assertEquals(1200, updated.Balance__c);
    }

    @isTest
    static void testWithdrawalDecreasesBalance() {
        Bank_Account__c acct = [SELECT Id, Balance__c FROM Bank_Account__c WHERE Account_Type__c = 'Checking' LIMIT 1];

        Test.startTest();
        insert new Transaction__c(
            Transaction_Type__c = 'Withdrawal',
            Amount__c = 300,
            Bank_Account__c = acct.Id
        );
        Test.stopTest();

        Bank_Account__c updated = [SELECT Balance__c FROM Bank_Account__c WHERE Id = :acct.Id];
        System.assertEquals(700, updated.Balance__c);
    }

    @isTest
    static void testOverdraftIsBlocked() {
        Bank_Account__c acct = [SELECT Id, Balance__c FROM Bank_Account__c WHERE Account_Type__c = 'Checking' LIMIT 1];

        Boolean threw = false;
        Test.startTest();
        try {
            insert new Transaction__c(
                Transaction_Type__c = 'Withdrawal',
                Amount__c = 5000,
                Bank_Account__c = acct.Id
            );
        } catch (DmlException e) {
            threw = true;
            System.assert(e.getMessage().contains('Insufficient balance'));
        }
        Test.stopTest();

        System.assertEquals(true, threw);
    }

    @isTest
    static void testTransferMovesFundsBetweenAccounts() {
        Bank_Account__c checking = [SELECT Id, Balance__c FROM Bank_Account__c WHERE Account_Type__c = 'Checking' LIMIT 1];
        Bank_Account__c savings = [SELECT Id, Balance__c FROM Bank_Account__c WHERE Account_Type__c = 'Savings' LIMIT 1];

        Test.startTest();
        insert new Transaction__c(
            Transaction_Type__c = 'Transfer Out',
            Amount__c = 150,
            Bank_Account__c = checking.Id,
            Related_Account__c = savings.Id
        );
        Test.stopTest();

        Bank_Account__c updatedChecking = [SELECT Balance__c FROM Bank_Account__c WHERE Id = :checking.Id];
        Bank_Account__c updatedSavings = [SELECT Balance__c FROM Bank_Account__c WHERE Id = :savings.Id];

        System.assertEquals(850, updatedChecking.Balance__c);
        System.assertEquals(650, updatedSavings.Balance__c);
    }
}
