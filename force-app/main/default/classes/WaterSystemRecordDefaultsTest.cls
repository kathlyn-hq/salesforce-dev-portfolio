@IsTest
private class WaterSystemRecordDefaultsTest {
    private static final String USER_ALIAS = 'wtauto';

    @TestSetup
    static void createAutomationUser() {
        User automationUser = new User(
            Alias = USER_ALIAS,
            Email = 'water.automation.' + DateTime.now().getTime() + '@example.test',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Automation',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = UserInfo.getProfileId(),
            TimeZoneSidKey = 'Asia/Manila',
            Username = 'water.automation.' + DateTime.now().getTime() + '@example.test'
        );
        insert automationUser;

        Map<String, Id> permissionIds = new Map<String, Id>();
        for (PermissionSet permission : [
            SELECT Id, Name
            FROM PermissionSet
            WHERE Name IN ('Water_Administrator_Function', 'Water_System_Staff_Base')
        ]) {
            permissionIds.put(permission.Name, permission.Id);
        }
        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = automationUser.Id,
                PermissionSetId = permissionIds.get('Water_Administrator_Function')
            ),
            new PermissionSetAssignment(
                AssigneeId = automationUser.Id,
                PermissionSetId = permissionIds.get('Water_System_Staff_Base')
            )
        };
    }

    @IsTest
    static void carriesForwardReadingAndPopulatesBillingAuditFields() {
        System.runAs(getAutomationUser()) {
            Resident__c resident = createResident();
            Water_Connection__c connection = createConnection(resident.Id);

            insert new Meter_Reading__c(
                Water_Connection__c = connection.Id,
                Reading_Date__c = Date.today().addMonths(-1),
                Current_Reading__c = 100
            );
            Meter_Reading__c currentReading = new Meter_Reading__c(
                Water_Connection__c = connection.Id,
                Reading_Date__c = Date.today(),
                Current_Reading__c = 115
            );
            insert currentReading;

            currentReading = [
                SELECT Previous_Reading__c, Current_Reading__c, Consumption__c, Read_By__c
                FROM Meter_Reading__c
                WHERE Id = :currentReading.Id
            ];
            System.assertEquals(100, currentReading.Previous_Reading__c);
            System.assertEquals(15, currentReading.Consumption__c);
            System.assertEquals(UserInfo.getUserId(), currentReading.Read_By__c);

            Billing__c bill = new Billing__c(
                Meter_Reading__c = currentReading.Id,
                Billing_Period_Start__c = Date.today().addMonths(-1),
                Amount_Due__c = 300,
                Due_Date__c = Date.today().addDays(15)
            );
            insert bill;
            bill = [
                SELECT Water_Connection__c, Consumption_Billed__c, Billing_Period_End__c, Prepared_By__c
                FROM Billing__c
                WHERE Id = :bill.Id
            ];
            System.assertEquals(connection.Id, bill.Water_Connection__c);
            System.assertEquals(15, bill.Consumption_Billed__c);
            System.assertEquals(Date.today(), bill.Billing_Period_End__c);
            System.assertEquals(UserInfo.getUserId(), bill.Prepared_By__c);

            Payment__c payment = new Payment__c(
                Billing__c = bill.Id,
                Amount_Paid__c = 300,
                Receipt_Number__c = 'AUTO-TEST-001',
                Payment_Method__c = 'Cash'
            );
            insert payment;
            payment = [
                SELECT Payment_Date__c, Payment_Status__c, Received_By__c,
                    Reviewed_By__c, Reviewed_At__c
                FROM Payment__c
                WHERE Id = :payment.Id
            ];
            System.assertEquals(Date.today(), payment.Payment_Date__c);
            System.assertEquals('Pending Review', payment.Payment_Status__c);
            System.assertEquals(null, payment.Received_By__c);

            payment.Payment_Status__c = 'Verified';
            update payment;
            payment = [
                SELECT Payment_Status__c, Received_By__c, Reviewed_By__c, Reviewed_At__c
                FROM Payment__c
                WHERE Id = :payment.Id
            ];
            System.assertEquals(UserInfo.getUserId(), payment.Received_By__c);
            System.assertEquals(UserInfo.getUserId(), payment.Reviewed_By__c);
            System.assertNotEquals(null, payment.Reviewed_At__c);
        }
    }

    @IsTest
    static void keepsManualPreviousReadingAndDatesResolvedRequests() {
        System.runAs(getAutomationUser()) {
            Resident__c resident = createResident();
            Water_Connection__c connection = createConnection(resident.Id);
            Meter_Reading__c reading = new Meter_Reading__c(
                Water_Connection__c = connection.Id,
                Reading_Date__c = Date.today(),
                Previous_Reading__c = 40,
                Current_Reading__c = 50
            );
            insert reading;
            System.assertEquals(40, [
                SELECT Previous_Reading__c FROM Meter_Reading__c WHERE Id = :reading.Id
            ].Previous_Reading__c);

            Service_Request__c request = new Service_Request__c(
                Resident__c = resident.Id,
                Water_Connection__c = connection.Id,
                Type__c = 'Repair',
                Description__c = 'Repair the meter box.'
            );
            insert request;
            request = [SELECT Status__c, Date_Submitted__c, Date_Resolved__c FROM Service_Request__c WHERE Id = :request.Id];
            System.assertEquals('Submitted', request.Status__c);
            System.assertEquals(Date.today(), request.Date_Submitted__c);
            System.assertEquals(null, request.Date_Resolved__c);

            request.Status__c = 'Resolved';
            update request;
            System.assertEquals(Date.today(), [
                SELECT Date_Resolved__c FROM Service_Request__c WHERE Id = :request.Id
            ].Date_Resolved__c);

            request.Status__c = 'In Progress';
            update request;
            System.assertEquals(null, [
                SELECT Date_Resolved__c FROM Service_Request__c WHERE Id = :request.Id
            ].Date_Resolved__c);
        }
    }

    private static User getAutomationUser() {
        return [SELECT Id FROM User WHERE Alias = :USER_ALIAS LIMIT 1];
    }

    private static Resident__c createResident() {
        Resident__c resident = new Resident__c(
            First_Name__c = 'Automation',
            Last_Name__c = 'Resident',
            Service_Address__c = 'Automation Test Address',
            Status__c = 'Active',
            Date_Registered__c = Date.today()
        );
        insert resident;
        return resident;
    }

    private static Water_Connection__c createConnection(Id residentId) {
        Water_Connection__c connection = new Water_Connection__c(
            Resident__c = residentId,
            Meter_Number__c = 'AUTO-' + String.valueOf(DateTime.now().getTime()),
            Service_Address__c = 'Automation Test Address',
            Connection_Date__c = Date.today(),
            Status__c = 'Active'
        );
        insert connection;
        return connection;
    }
}
