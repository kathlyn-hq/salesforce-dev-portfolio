@IsTest
private class BillingPaymentReviewControllerTest {
    @TestSetup
    static void createData() {
        Profile profile = [SELECT Id FROM Profile WHERE Id = :UserInfo.getProfileId()];
        String uniqueKey = String.valueOf(DateTime.now().getTime());
        User billingUser = new User(
            Alias = 'billtest',
            Email = 'billing.' + uniqueKey + '@example.test',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Billing Tester',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = profile.Id,
            TimeZoneSidKey = 'Asia/Manila',
            Username = 'billing.' + uniqueKey + '@example.test'
        );
        insert billingUser;

        Map<String, Id> permissionIds = new Map<String, Id>();
        for (PermissionSet permission : [
            SELECT Id, Name
            FROM PermissionSet
            WHERE Name IN ('Water_Billing_Function', 'Water_System_Staff_Base')
        ]) {
            permissionIds.put(permission.Name, permission.Id);
        }
        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = billingUser.Id,
                PermissionSetId = permissionIds.get('Water_Billing_Function')
            ),
            new PermissionSetAssignment(
                AssigneeId = billingUser.Id,
                PermissionSetId = permissionIds.get('Water_System_Staff_Base')
            )
        };

        System.runAs(billingUser) {
            Resident__c resident = new Resident__c(
                First_Name__c = 'Payment',
                Last_Name__c = 'Resident',
                Service_Address__c = 'Payment Review Address',
                Status__c = 'Active',
                Date_Registered__c = Date.today()
            );
            insert resident;
            Water_Connection__c connection = new Water_Connection__c(
                Resident__c = resident.Id,
                Meter_Number__c = 'PAY-REVIEW-001',
                Service_Address__c = 'Payment Review Address',
                Connection_Date__c = Date.today().addYears(-1),
                Status__c = 'Active'
            );
            insert connection;
            Billing__c bill = new Billing__c(
                Water_Connection__c = connection.Id,
                Billing_Period_Start__c = Date.today().addMonths(-1),
                Billing_Period_End__c = Date.today(),
                Consumption_Billed__c = 10,
                Amount_Due__c = 200,
                Due_Date__c = Date.today().addDays(10)
            );
            insert bill;
            insert new Payment__c(
                Billing__c = bill.Id,
                Payment_Date__c = Date.today(),
                Amount_Paid__c = 100,
                Receipt_Number__c = 'PAY-REVIEW-REF',
                Payment_Method__c = 'GCash',
                Payment_Status__c = 'Pending Review',
                Resident_Submitted__c = true
            );
        }
    }

    @IsTest
    static void billingStaffCanListAndVerifyPendingPayment() {
        User billingUser = [SELECT Id FROM User WHERE Alias = 'billtest' LIMIT 1];
        System.runAs(billingUser) {
            Test.startTest();
            List<BillingPaymentReviewController.PendingPayment> pending =
                BillingPaymentReviewController.getPendingPayments();
            System.assertEquals(1, pending.size());
            BillingPaymentReviewController.reviewPayment(pending[0].paymentId, 'Verified');
            Test.stopTest();

            Payment__c reviewed = [
                SELECT Payment_Status__c, Reviewed_By__c, Reviewed_At__c, Received_By__c
                FROM Payment__c
                WHERE Id = :pending[0].paymentId
            ];
            System.assertEquals('Verified', reviewed.Payment_Status__c);
            System.assertEquals(billingUser.Id, reviewed.Reviewed_By__c);
            System.assertNotEquals(null, reviewed.Reviewed_At__c);
            System.assertEquals(billingUser.Id, reviewed.Received_By__c);
        }
    }
}
