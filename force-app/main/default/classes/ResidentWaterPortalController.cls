public without sharing class ResidentWaterPortalController {
    @TestVisible
    private static Id testResidentId;

    private static final Set<String> ALLOWED_REQUEST_TYPES = new Set<String>{
        'Leak',
        'No Water',
        'New Connection',
        'Repair',
        'Billing Concern',
        'Other'
    };
    private static final Set<String> ALLOWED_RESIDENT_PAYMENT_METHODS = new Set<String>{
        'GCash',
        'PayMaya',
        'QR Code'
    };

    public class PortalData {
        @AuraEnabled public String residentName { get; set; }
        @AuraEnabled public List<Water_Connection__c> connections { get; set; }
        @AuraEnabled public List<Meter_Reading__c> readings { get; set; }
        @AuraEnabled public List<Billing__c> billings { get; set; }
        @AuraEnabled public List<Payment__c> payments { get; set; }
        @AuraEnabled public List<Service_Request__c> serviceRequests { get; set; }
        @AuraEnabled public List<Document_Record__c> documents { get; set; }
    }

    @AuraEnabled(cacheable=true)
    public static PortalData getPortalData() {
        Id residentId = getCurrentResidentId(false);
        if (residentId == null) {
            return createEmptyPortalData();
        }
        String residentName = [SELECT Full_Name__c FROM Resident__c WHERE Id = :residentId].Full_Name__c;
        Set<Id> connectionIds = new Set<Id>();

        List<Water_Connection__c> connections = [
            SELECT Id, Name, Meter_Number__c, Service_Address__c, Purok__c,
                Connection_Date__c, Status__c
            FROM Water_Connection__c
            WHERE Resident__c = :residentId
            ORDER BY Connection_Date__c DESC
            LIMIT 50
        ];
        for (Water_Connection__c connection : connections) {
            connectionIds.add(connection.Id);
        }

        List<Meter_Reading__c> readings = connectionIds.isEmpty()
            ? new List<Meter_Reading__c>()
            : [
                SELECT Id, Name, Water_Connection__c, Water_Connection__r.Name,
                    Reading_Date__c, Previous_Reading__c, Current_Reading__c, Consumption__c
                FROM Meter_Reading__c
                WHERE Water_Connection__c IN :connectionIds
                ORDER BY Reading_Date__c DESC
                LIMIT 200
            ];

        List<Billing__c> billings = connectionIds.isEmpty()
            ? new List<Billing__c>()
            : [
                SELECT Id, Name, Water_Connection__c, Water_Connection__r.Name,
                    Billing_Period_Start__c, Billing_Period_End__c, Consumption_Billed__c,
                    Amount_Due__c, Total_Paid__c, Balance__c, Due_Date__c, Status__c
                FROM Billing__c
                WHERE Water_Connection__c IN :connectionIds
                ORDER BY Billing_Period_End__c DESC
                LIMIT 200
            ];

        Set<Id> billingIds = new Map<Id, Billing__c>(billings).keySet();
        List<Payment__c> payments = billingIds.isEmpty()
            ? new List<Payment__c>()
            : [
                SELECT Id, Name, Billing__c, Billing__r.Name, Payment_Date__c,
                    Amount_Paid__c, Receipt_Number__c, Payment_Method__c,
                    Payment_Status__c, Reviewed_At__c, Review_Notes__c,
                    Resident_Submitted__c
                FROM Payment__c
                WHERE Billing__c IN :billingIds
                ORDER BY Payment_Date__c DESC
                LIMIT 300
            ];

        List<Service_Request__c> requests = [
            SELECT Id, Name, Water_Connection__c, Water_Connection__r.Name, Type__c,
                Description__c, Status__c, Date_Submitted__c, Date_Resolved__c, Resolution__c
            FROM Service_Request__c
            WHERE Resident__c = :residentId
            ORDER BY Date_Submitted__c DESC
            LIMIT 200
        ];

        List<Document_Record__c> documents = connectionIds.isEmpty()
            ? [
                SELECT Id, Name, Document_Type__c, Document_Date__c, Reference_Number__c,
                    Description__c, Water_Connection__c
                FROM Document_Record__c
                WHERE Water_Resident__c = :residentId
                ORDER BY Document_Date__c DESC NULLS LAST
                LIMIT 200
            ]
            : [
                SELECT Id, Name, Document_Type__c, Document_Date__c, Reference_Number__c,
                    Description__c, Water_Connection__c, Water_Connection__r.Name
                FROM Document_Record__c
                WHERE Water_Resident__c = :residentId OR Water_Connection__c IN :connectionIds
                ORDER BY Document_Date__c DESC NULLS LAST
                LIMIT 200
            ];

        PortalData result = new PortalData();
        result.residentName = residentName;
        result.connections = (List<Water_Connection__c>) Security.stripInaccessible(AccessType.READABLE, connections).getRecords();
        result.readings = (List<Meter_Reading__c>) Security.stripInaccessible(AccessType.READABLE, readings).getRecords();
        result.billings = (List<Billing__c>) Security.stripInaccessible(AccessType.READABLE, billings).getRecords();
        result.payments = (List<Payment__c>) Security.stripInaccessible(AccessType.READABLE, payments).getRecords();
        result.serviceRequests = (List<Service_Request__c>) Security.stripInaccessible(AccessType.READABLE, requests).getRecords();
        result.documents = (List<Document_Record__c>) Security.stripInaccessible(AccessType.READABLE, documents).getRecords();
        return result;
    }

    @AuraEnabled
    public static Id submitServiceRequest(Id connectionId, String requestType, String description) {
        Id residentId = getCurrentResidentId(true);
        String cleanDescription = String.isBlank(description) ? null : description.trim();

        if (!ALLOWED_REQUEST_TYPES.contains(requestType)) {
            throw new AuraHandledException('Select a valid request type.');
        }
        if (String.isBlank(cleanDescription)) {
            throw new AuraHandledException('Enter a description of the concern.');
        }
        if (cleanDescription.length() > 32768) {
            throw new AuraHandledException('The description is too long.');
        }

        if (connectionId != null) {
            Integer ownedConnectionCount = [
                SELECT COUNT()
                FROM Water_Connection__c
                WHERE Id = :connectionId AND Resident__c = :residentId
            ];
            if (ownedConnectionCount != 1) {
                throw new AuraHandledException('The selected water connection is not available to this account.');
            }
        } else if (requestType != 'New Connection') {
            throw new AuraHandledException('Select a water connection for this request type.');
        }

        if (!Schema.sObjectType.Service_Request__c.isCreateable()) {
            throw new AuraHandledException('Your account cannot create service requests.');
        }

        Service_Request__c request = new Service_Request__c(
            Water_Connection__c = connectionId,
            Type__c = requestType,
            Description__c = cleanDescription,
            Status__c = 'Submitted',
            Date_Submitted__c = Date.today()
        );
        List<SObject> creatableRecords = Security.stripInaccessible(
            AccessType.CREATABLE,
            new List<Service_Request__c>{ request }
        ).getRecords();
        if (creatableRecords.isEmpty()) {
            throw new AuraHandledException('Your account cannot create service requests.');
        }
        Service_Request__c creatableRequest = (Service_Request__c) creatableRecords[0];
        creatableRequest.Resident__c = residentId;
        insert creatableRequest;
        return creatableRequest.Id;
    }

    @AuraEnabled
    public static Id submitPayment(
        Id billingId,
        Decimal amount,
        String paymentMethod,
        String paymentReference
    ) {
        Id residentId = getCurrentResidentId(true);
        String cleanReference = String.isBlank(paymentReference) ? null : paymentReference.trim();

        if (billingId == null) {
            throw new AuraHandledException('Select the bill you paid.');
        }
        if (amount == null || amount <= 0) {
            throw new AuraHandledException('Enter a payment amount greater than zero.');
        }
        if (!ALLOWED_RESIDENT_PAYMENT_METHODS.contains(paymentMethod)) {
            throw new AuraHandledException('Select GCash, PayMaya, or QR Code.');
        }
        if (String.isBlank(cleanReference)) {
            throw new AuraHandledException('Enter the payment transaction reference.');
        }
        if (cleanReference.length() > 80) {
            throw new AuraHandledException('The payment reference must be 80 characters or fewer.');
        }

        List<Billing__c> ownedBills = [
            SELECT Id, Balance__c
            FROM Billing__c
            WHERE Id = :billingId
                AND Water_Connection__r.Resident__c = :residentId
            LIMIT 1
        ];
        if (ownedBills.isEmpty()) {
            throw new AuraHandledException('The selected bill is not available to this account.');
        }
        Decimal currentBalance = ownedBills[0].Balance__c == null ? 0 : ownedBills[0].Balance__c;
        if (currentBalance <= 0) {
            throw new AuraHandledException('This bill is already fully paid.');
        }

        AggregateResult pendingResult = [
            SELECT SUM(Amount_Paid__c) pendingTotal
            FROM Payment__c
            WHERE Billing__c = :billingId
                AND Payment_Status__c = 'Pending Review'
        ];
        Decimal pendingTotal = (Decimal) pendingResult.get('pendingTotal');
        pendingTotal = pendingTotal == null ? 0 : pendingTotal;
        if (amount + pendingTotal > currentBalance) {
            throw new AuraHandledException(
                'The amount exceeds the remaining balance after pending payment submissions.'
            );
        }
        if ([SELECT COUNT() FROM Payment__c WHERE Receipt_Number__c = :cleanReference] > 0) {
            throw new AuraHandledException('That payment reference has already been submitted.');
        }
        if (!Schema.sObjectType.Payment__c.isCreateable()) {
            throw new AuraHandledException('Your account cannot submit payments.');
        }

        Payment__c userPaymentFields = new Payment__c(
            Billing__c = billingId,
            Amount_Paid__c = amount,
            Receipt_Number__c = cleanReference,
            Payment_Method__c = paymentMethod
        );
        List<SObject> creatablePayments = Security.stripInaccessible(
            AccessType.CREATABLE,
            new List<Payment__c>{ userPaymentFields }
        ).getRecords();
        if (creatablePayments.isEmpty()) {
            throw new AuraHandledException('Your account cannot submit payments.');
        }

        Payment__c payment = (Payment__c) creatablePayments[0];
        payment.Payment_Date__c = Date.today();
        payment.Payment_Status__c = 'Pending Review';
        payment.Resident_Submitted__c = true;
        insert payment;
        return payment.Id;
    }

    private static PortalData createEmptyPortalData() {
        PortalData result = new PortalData();
        result.residentName = UserInfo.getName();
        result.connections = new List<Water_Connection__c>();
        result.readings = new List<Meter_Reading__c>();
        result.billings = new List<Billing__c>();
        result.payments = new List<Payment__c>();
        result.serviceRequests = new List<Service_Request__c>();
        result.documents = new List<Document_Record__c>();
        return result;
    }

    private static Id getCurrentResidentId(Boolean requireResident) {
        if (Test.isRunningTest() && testResidentId != null) {
            return testResidentId;
        }
        User currentUser = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()];
        if (currentUser.ContactId != null) {
            List<Resident__c> linkedResidents = [
                SELECT Id
                FROM Resident__c
                WHERE Portal_Contact__c = :currentUser.ContactId
                ORDER BY CreatedDate ASC
                LIMIT 1
            ];
            if (!linkedResidents.isEmpty()) {
                return linkedResidents[0].Id;
            }
        }

        if (FeatureManagement.checkPermission('Water_Portal_Administration')) {
            List<Resident__c> demoResidents = [
                SELECT Id
                FROM Resident__c
                WHERE Is_Demo__c = true
                ORDER BY CreatedDate ASC
                LIMIT 1
            ];
            if (!demoResidents.isEmpty()) {
                return demoResidents[0].Id;
            }
        }

        if (requireResident) {
            throw new AuraHandledException('This portal account is not linked to a Resident record.');
        }
        return null;
    }
}
