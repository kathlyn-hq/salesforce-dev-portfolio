@IsTest
private class ResidentWaterPortalControllerTest {
    private static final String ADMIN_ALIAS = 'wtadmin';
    private static final String PORTAL_ALIAS = 'wtportal';

    @TestSetup
    static void createData() {
        Profile testProfile = [SELECT Id FROM Profile WHERE Id = :UserInfo.getProfileId()];
        String uniqueKey = String.valueOf(DateTime.now().getTime());
        User waterAdmin = createUser(testProfile.Id, ADMIN_ALIAS, 'water.admin.' + uniqueKey + '@example.test');
        User portalUser = createUser(testProfile.Id, PORTAL_ALIAS, 'water.portal.' + uniqueKey + '@example.test');
        insert new List<User>{ waterAdmin, portalUser };

        Map<String, Id> permissionIds = new Map<String, Id>();
        for (PermissionSet permission : [
            SELECT Id, Name
            FROM PermissionSet
            WHERE Name IN ('Water_Administrator_Function', 'Water_System_Staff_Base', 'Water_Resident_Portal')
        ]) {
            permissionIds.put(permission.Name, permission.Id);
        }
        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId = waterAdmin.Id, PermissionSetId = permissionIds.get('Water_Administrator_Function')),
            new PermissionSetAssignment(AssigneeId = waterAdmin.Id, PermissionSetId = permissionIds.get('Water_System_Staff_Base')),
            new PermissionSetAssignment(AssigneeId = portalUser.Id, PermissionSetId = permissionIds.get('Water_Resident_Portal'))
        };

        System.runAs(waterAdmin) {
            Resident__c resident = new Resident__c(
                First_Name__c = 'Test',
                Last_Name__c = 'Resident',
                Service_Address__c = 'Test Address',
                Status__c = 'Active',
                Date_Registered__c = Date.today(),
                Is_Demo__c = true
            );
            insert resident;

            Water_Connection__c connection = new Water_Connection__c(
                Resident__c = resident.Id,
                Meter_Number__c = 'TEST-METER-001',
                Service_Address__c = 'Test Address',
                Purok__c = 'Purok 1',
                Connection_Date__c = Date.today().addYears(-1),
                Status__c = 'Active'
            );
            insert connection;

            Meter_Reading__c reading = new Meter_Reading__c(
                Water_Connection__c = connection.Id,
                Reading_Date__c = Date.today(),
                Previous_Reading__c = 100,
                Current_Reading__c = 112
            );
            insert reading;

            Billing__c billing = new Billing__c(
                Water_Connection__c = connection.Id,
                Meter_Reading__c = reading.Id,
                Billing_Period_Start__c = Date.today().addMonths(-1),
                Billing_Period_End__c = Date.today(),
                Consumption_Billed__c = 12,
                Amount_Due__c = 240,
                Due_Date__c = Date.today().addDays(10)
            );
            insert billing;

            insert new Payment__c(
                Billing__c = billing.Id,
                Payment_Date__c = Date.today(),
                Amount_Paid__c = 100,
                Receipt_Number__c = 'TEST-OR-001',
                Payment_Method__c = 'Cash'
            );

            insert new Service_Request__c(
                Resident__c = resident.Id,
                Water_Connection__c = connection.Id,
                Type__c = 'Leak',
                Description__c = 'Test leak concern',
                Status__c = 'Submitted',
                Date_Submitted__c = Date.today()
            );

            insert new Document_Record__c(
                Water_Resident__c = resident.Id,
                Water_Connection__c = connection.Id,
                Document_Type__c = 'Application',
                Document_Date__c = Date.today(),
                Reference_Number__c = 'TEST-DOC-001'
            );
        }
    }

    @IsTest
    static void returnsOnlyTheLinkedResidentsData() {
        Resident__c resident = [SELECT Id FROM Resident__c WHERE Last_Name__c = 'Resident' LIMIT 1];
        ResidentWaterPortalController.testResidentId = resident.Id;

        System.runAs(getPortalUser()) {
            Test.startTest();
            ResidentWaterPortalController.PortalData result = ResidentWaterPortalController.getPortalData();
            Test.stopTest();

            System.assertEquals(1, result.connections.size());
            System.assertEquals(1, result.readings.size());
            System.assertEquals(1, result.billings.size());
            System.assertEquals(1, result.payments.size());
            System.assertEquals(1, result.serviceRequests.size());
            System.assertEquals(1, result.documents.size());
        }
    }

    @IsTest
    static void submitsAConcernForAnOwnedConnection() {
        Resident__c resident = [SELECT Id FROM Resident__c WHERE Last_Name__c = 'Resident' LIMIT 1];
        Water_Connection__c connection = [
            SELECT Id FROM Water_Connection__c WHERE Resident__c = :resident.Id LIMIT 1
        ];
        ResidentWaterPortalController.testResidentId = resident.Id;

        Id requestId;
        System.runAs(getPortalUser()) {
            Test.startTest();
            requestId = ResidentWaterPortalController.submitServiceRequest(
                connection.Id,
                'No Water',
                'No water since this morning.'
            );
            Test.stopTest();
        }

        System.runAs(getAdminUser()) {
            Service_Request__c createdRequest = [
                SELECT Resident__c, Water_Connection__c, Type__c, Status__c
                FROM Service_Request__c
                WHERE Id = :requestId
            ];
            System.assertEquals(resident.Id, createdRequest.Resident__c);
            System.assertEquals(connection.Id, createdRequest.Water_Connection__c);
            System.assertEquals('No Water', createdRequest.Type__c);
            System.assertEquals('Submitted', createdRequest.Status__c);
        }
    }

    @IsTest
    static void createsATemporaryPaymentPendingBillingReview() {
        Resident__c resident = [SELECT Id FROM Resident__c WHERE Last_Name__c = 'Resident' LIMIT 1];
        Billing__c bill = [
            SELECT Id FROM Billing__c WHERE Water_Connection__r.Resident__c = :resident.Id LIMIT 1
        ];
        ResidentWaterPortalController.testResidentId = resident.Id;

        Id paymentId;
        System.runAs(getPortalUser()) {
            Test.startTest();
            paymentId = ResidentWaterPortalController.submitPayment(
                bill.Id,
                50,
                'PayMaya',
                'PORTAL-PAYMENT-001'
            );
            Test.stopTest();
        }

        System.runAs(getAdminUser()) {
            Payment__c payment = [
                SELECT Billing__c, Amount_Paid__c, Payment_Method__c,
                    Receipt_Number__c, Payment_Status__c, Resident_Submitted__c,
                    Received_By__c
                FROM Payment__c
                WHERE Id = :paymentId
            ];
            System.assertEquals(bill.Id, payment.Billing__c);
            System.assertEquals(50, payment.Amount_Paid__c);
            System.assertEquals('PayMaya', payment.Payment_Method__c);
            System.assertEquals('Pending Review', payment.Payment_Status__c);
            System.assertEquals(true, payment.Resident_Submitted__c);
            System.assertEquals(null, payment.Received_By__c);
        }
    }

    @IsTest
    static void rejectsAConnectionOwnedByAnotherResident() {
        Water_Connection__c otherConnection;
        System.runAs(getAdminUser()) {
            Resident__c otherResident = new Resident__c(
                Last_Name__c = 'Other',
                Service_Address__c = 'Other Address',
                Status__c = 'Active',
                Date_Registered__c = Date.today()
            );
            insert otherResident;
            otherConnection = new Water_Connection__c(
                Resident__c = otherResident.Id,
                Meter_Number__c = 'TEST-METER-OTHER',
                Service_Address__c = 'Other Address',
                Connection_Date__c = Date.today(),
                Status__c = 'Active'
            );
            insert otherConnection;
        }

        Resident__c resident = [SELECT Id FROM Resident__c WHERE Last_Name__c = 'Resident' LIMIT 1];
        ResidentWaterPortalController.testResidentId = resident.Id;

        Boolean rejected = false;
        System.runAs(getPortalUser()) {
            Test.startTest();
            try {
                ResidentWaterPortalController.submitServiceRequest(
                    otherConnection.Id,
                    'Repair',
                    'Attempted request for another connection.'
                );
            } catch (AuraHandledException expected) {
                rejected = true;
            }
            Test.stopTest();
        }
        System.assert(rejected, 'A resident must not submit a request for another resident connection.');
    }

    @IsTest
    static void permitsANewConnectionRequestWithoutAConnection() {
        Resident__c resident = [SELECT Id FROM Resident__c WHERE Last_Name__c = 'Resident' LIMIT 1];
        ResidentWaterPortalController.testResidentId = resident.Id;

        Id requestId;
        System.runAs(getPortalUser()) {
            Test.startTest();
            requestId = ResidentWaterPortalController.submitServiceRequest(
                null,
                'New Connection',
                'Requesting a new service connection.'
            );
            Test.stopTest();
        }

        System.runAs(getAdminUser()) {
            Service_Request__c createdRequest = [
                SELECT Water_Connection__c, Type__c FROM Service_Request__c WHERE Id = :requestId
            ];
            System.assertEquals(null, createdRequest.Water_Connection__c);
            System.assertEquals('New Connection', createdRequest.Type__c);
        }
    }

    @IsTest
    static void rejectsInvalidRequestInput() {
        Resident__c resident = [SELECT Id FROM Resident__c WHERE Last_Name__c = 'Resident' LIMIT 1];
        ResidentWaterPortalController.testResidentId = resident.Id;

        System.runAs(getPortalUser()) {
            Boolean invalidTypeRejected = false;
            Boolean missingConnectionRejected = false;
            try {
                ResidentWaterPortalController.submitServiceRequest(null, 'Invalid', 'Invalid type.');
            } catch (AuraHandledException expected) {
                invalidTypeRejected = true;
            }
            try {
                ResidentWaterPortalController.submitServiceRequest(null, 'Leak', 'Missing connection.');
            } catch (AuraHandledException expected) {
                missingConnectionRejected = true;
            }
            System.assert(invalidTypeRejected);
            System.assert(missingConnectionRejected);
        }
    }

    @IsTest
    static void returnsAnEmptyPreviewForAnInternalUser() {
        ResidentWaterPortalController.testResidentId = null;

        System.runAs(getPortalUser()) {
            Test.startTest();
            ResidentWaterPortalController.PortalData result = ResidentWaterPortalController.getPortalData();
            Test.stopTest();

            System.assertEquals(0, result.connections.size());
            System.assertEquals(0, result.billings.size());
            System.assertEquals(0, result.serviceRequests.size());
        }
    }

    @IsTest
    static void returnsTheMarkedDemoResidentForAnAdministrator() {
        ResidentWaterPortalController.testResidentId = null;

        System.runAs(getAdminUser()) {
            Test.startTest();
            ResidentWaterPortalController.PortalData result = ResidentWaterPortalController.getPortalData();
            Test.stopTest();

            System.assertEquals('Test Resident', result.residentName);
            System.assertEquals(1, result.connections.size());
            System.assertEquals(1, result.billings.size());
            System.assertEquals(1, result.serviceRequests.size());
        }
    }

    private static User createUser(Id profileId, String alias, String username) {
        return new User(
            Alias = alias,
            Email = username,
            EmailEncodingKey = 'UTF-8',
            LastName = alias,
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = profileId,
            TimeZoneSidKey = 'Asia/Manila',
            Username = username
        );
    }

    private static User getAdminUser() {
        return [SELECT Id FROM User WHERE Alias = :ADMIN_ALIAS LIMIT 1];
    }

    private static User getPortalUser() {
        return [SELECT Id FROM User WHERE Alias = :PORTAL_ALIAS LIMIT 1];
    }
}
