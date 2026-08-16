// Idempotent sample data for the administrator-only Resident Preview.
List<Resident__c> existingDemoResidents = [
    SELECT Id
    FROM Resident__c
    WHERE Is_Demo__c = true
    ORDER BY CreatedDate ASC
    LIMIT 1
];

Resident__c demoResident;
if (existingDemoResidents.isEmpty()) {
    demoResident = new Resident__c(
        First_Name__c = 'Demo',
        Last_Name__c = 'Resident',
        Mobile_Number__c = '0917-000-0000',
        Email__c = 'demo.resident@example.test',
        Service_Address__c = '123 Sample Street, Barangay Demo',
        Purok__c = 'Purok 1',
        Status__c = 'Active',
        Date_Registered__c = Date.today().addYears(-2),
        Is_Demo__c = true,
        Notes__c = 'Fictional training record. Do not use for real resident activity.'
    );
    insert demoResident;
} else {
    demoResident = existingDemoResidents[0];
}

List<Water_Connection__c> demoConnections = [
    SELECT Id, Connection_Date__c
    FROM Water_Connection__c
    WHERE Resident__c = :demoResident.Id
        AND Meter_Number__c = 'DEMO-MTR-001'
    LIMIT 1
];

Water_Connection__c demoConnection;
if (demoConnections.isEmpty()) {
    demoConnection = new Water_Connection__c(
        Resident__c = demoResident.Id,
        Meter_Number__c = 'DEMO-MTR-001',
        Service_Address__c = '123 Sample Street, Barangay Demo',
        Purok__c = 'Purok 1',
        Connection_Date__c = Date.today().addYears(-2),
        Status__c = 'Active',
        Notes__c = 'Fictional training record. Do not use for actual billing.'
    );
    insert demoConnection;
} else {
    demoConnection = demoConnections[0];
}

Date recentPeriodEnd = Date.today().toStartOfMonth().addDays(-1);
Date recentPeriodStart = recentPeriodEnd.toStartOfMonth();
Date olderPeriodEnd = recentPeriodStart.addDays(-1);
Date olderPeriodStart = olderPeriodEnd.toStartOfMonth();

Map<Date, Meter_Reading__c> readingsByDate = new Map<Date, Meter_Reading__c>();
for (Meter_Reading__c reading : [
    SELECT Id, Reading_Date__c
    FROM Meter_Reading__c
    WHERE Water_Connection__c = :demoConnection.Id
        AND Reading_Date__c IN :new Set<Date>{ olderPeriodEnd, recentPeriodEnd }
]) {
    readingsByDate.put(reading.Reading_Date__c, reading);
}

if (!readingsByDate.containsKey(olderPeriodEnd)) {
    Meter_Reading__c olderReading = new Meter_Reading__c(
        Water_Connection__c = demoConnection.Id,
        Reading_Date__c = olderPeriodEnd,
        Previous_Reading__c = 100,
        Current_Reading__c = 112,
        Read_By__c = UserInfo.getUserId(),
        Reader_Notes__c = 'Routine monthly reading.'
    );
    insert olderReading;
    readingsByDate.put(olderPeriodEnd, olderReading);
}

if (!readingsByDate.containsKey(recentPeriodEnd)) {
    Meter_Reading__c recentReading = new Meter_Reading__c(
        Water_Connection__c = demoConnection.Id,
        Reading_Date__c = recentPeriodEnd,
        Previous_Reading__c = 112,
        Current_Reading__c = 126,
        Read_By__c = UserInfo.getUserId(),
        Reader_Notes__c = 'Routine monthly reading; meter seal intact.'
    );
    insert recentReading;
    readingsByDate.put(recentPeriodEnd, recentReading);
}

Map<Id, Billing__c> billsByReading = new Map<Id, Billing__c>();
Set<Id> demoReadingIds = new Set<Id>();
for (Meter_Reading__c demoReading : readingsByDate.values()) {
    demoReadingIds.add(demoReading.Id);
}
for (Billing__c bill : [
    SELECT Id, Meter_Reading__c
    FROM Billing__c
    WHERE Water_Connection__c = :demoConnection.Id
        AND Meter_Reading__c IN :demoReadingIds
]) {
    billsByReading.put(bill.Meter_Reading__c, bill);
}

Meter_Reading__c olderReading = readingsByDate.get(olderPeriodEnd);
if (!billsByReading.containsKey(olderReading.Id)) {
    Billing__c olderBill = new Billing__c(
        Water_Connection__c = demoConnection.Id,
        Meter_Reading__c = olderReading.Id,
        Billing_Period_Start__c = olderPeriodStart,
        Billing_Period_End__c = olderPeriodEnd,
        Consumption_Billed__c = 12,
        Amount_Due__c = 240,
        Due_Date__c = olderPeriodEnd.addDays(15),
        Prepared_By__c = UserInfo.getUserId()
    );
    insert olderBill;
    billsByReading.put(olderReading.Id, olderBill);
}

Meter_Reading__c recentReading = readingsByDate.get(recentPeriodEnd);
if (!billsByReading.containsKey(recentReading.Id)) {
    Billing__c recentBill = new Billing__c(
        Water_Connection__c = demoConnection.Id,
        Meter_Reading__c = recentReading.Id,
        Billing_Period_Start__c = recentPeriodStart,
        Billing_Period_End__c = recentPeriodEnd,
        Consumption_Billed__c = 14,
        Amount_Due__c = 280,
        Due_Date__c = Date.today().addDays(10),
        Prepared_By__c = UserInfo.getUserId()
    );
    insert recentBill;
    billsByReading.put(recentReading.Id, recentBill);
}

Billing__c paidBill = billsByReading.get(olderReading.Id);
if ([SELECT COUNT() FROM Payment__c WHERE Receipt_Number__c = 'DEMO-OR-001'] == 0) {
    insert new Payment__c(
        Billing__c = paidBill.Id,
        Payment_Date__c = paidBill.Due_Date__c.addDays(-2),
        Amount_Paid__c = 240,
        Receipt_Number__c = 'DEMO-OR-001',
        Payment_Method__c = 'Cash',
        Payment_Status__c = 'Verified',
        Received_By__c = UserInfo.getUserId(),
        Notes__c = 'Full payment for the older sample bill.'
    );
}

Billing__c partialBill = billsByReading.get(recentReading.Id);
if ([SELECT COUNT() FROM Payment__c WHERE Receipt_Number__c = 'DEMO-OR-002'] == 0) {
    insert new Payment__c(
        Billing__c = partialBill.Id,
        Payment_Date__c = Date.today(),
        Amount_Paid__c = 100,
        Receipt_Number__c = 'DEMO-OR-002',
        Payment_Method__c = 'GCash',
        Payment_Status__c = 'Pending Review',
        Resident_Submitted__c = true,
        Notes__c = 'Partial payment demonstrating the remaining balance.'
    );
}

Set<String> existingDemoRequestDescriptions = new Set<String>();
for (Service_Request__c existingRequest : [
    SELECT Description__c
    FROM Service_Request__c
    WHERE Resident__c = :demoResident.Id
]) {
    existingDemoRequestDescriptions.add(existingRequest.Description__c);
}

if (!existingDemoRequestDescriptions.contains('Demo: small leak beside the meter box.')) {
    insert new Service_Request__c(
        Resident__c = demoResident.Id,
        Water_Connection__c = demoConnection.Id,
        Type__c = 'Leak',
        Description__c = 'Demo: small leak beside the meter box.',
        Status__c = 'Resolved',
        Date_Submitted__c = Date.today().addDays(-20),
        Date_Resolved__c = Date.today().addDays(-18),
        Assigned_To__c = UserInfo.getUserId(),
        Resolution__c = 'Demo: tightened the coupling and confirmed that the leak stopped.'
    );
}

if (!existingDemoRequestDescriptions.contains('Demo: please review the latest bill calculation.')) {
    insert new Service_Request__c(
        Resident__c = demoResident.Id,
        Water_Connection__c = demoConnection.Id,
        Type__c = 'Billing Concern',
        Description__c = 'Demo: please review the latest bill calculation.',
        Status__c = 'Submitted',
        Date_Submitted__c = Date.today()
    );
}

if ([SELECT COUNT() FROM Document_Record__c WHERE Reference_Number__c = 'DEMO-DOC-001'] == 0) {
    insert new Document_Record__c(
        Water_Resident__c = demoResident.Id,
        Water_Connection__c = demoConnection.Id,
        Document_Type__c = 'Application',
        Document_Date__c = demoConnection.Connection_Date__c,
        Reference_Number__c = 'DEMO-DOC-001',
        Description__c = 'Fictional original water-connection application.',
        Indexed_By__c = UserInfo.getUserId()
    );
}

if ([SELECT COUNT() FROM Document_Record__c WHERE Reference_Number__c = 'DEMO-DOC-002'] == 0) {
    insert new Document_Record__c(
        Water_Resident__c = demoResident.Id,
        Water_Connection__c = demoConnection.Id,
        Document_Type__c = 'Repair Record',
        Document_Date__c = Date.today().addDays(-18),
        Reference_Number__c = 'DEMO-DOC-002',
        Description__c = 'Fictional repair record for the resolved meter-box leak.',
        Indexed_By__c = UserInfo.getUserId()
    );
}

System.debug('Demo resident ready: ' + demoResident.Id);
