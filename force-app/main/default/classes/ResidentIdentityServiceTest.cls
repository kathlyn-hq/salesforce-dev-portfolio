@IsTest
private class ResidentIdentityServiceTest {
    @IsTest
    static void createsAndSynchronizesHiddenPortalIdentity() {
        Resident__c resident = new Resident__c(
            First_Name__c = 'Demo',
            Last_Name__c = 'Resident',
            Email__c = 'demo.resident@example.test',
            Mobile_Number__c = '09170000000',
            Service_Address__c = '123 Demo Street',
            Status__c = 'Active',
            Date_Registered__c = Date.today()
        );
        insert resident;

        resident = [
            SELECT Portal_Account__c, Portal_Contact__c
            FROM Resident__c
            WHERE Id = :resident.Id
            WITH SYSTEM_MODE
        ];
        System.assertNotEquals(null, resident.Portal_Account__c);
        System.assertNotEquals(null, resident.Portal_Contact__c);

        Contact portalContact = [
            SELECT AccountId, FirstName, LastName, Email, Phone, MailingStreet
            FROM Contact
            WHERE Id = :resident.Portal_Contact__c
            WITH SYSTEM_MODE
        ];
        System.assertEquals(resident.Portal_Account__c, portalContact.AccountId);
        System.assertEquals('Demo', portalContact.FirstName);
        System.assertEquals('Resident', portalContact.LastName);

        update new Resident__c(
            Id = resident.Id,
            First_Name__c = 'Updated',
            Last_Name__c = 'Resident',
            Email__c = 'updated.resident@example.test',
            Mobile_Number__c = '09171111111',
            Service_Address__c = '456 Updated Street'
        );
        portalContact = [
            SELECT FirstName, Email, Phone, MailingStreet
            FROM Contact
            WHERE Id = :portalContact.Id
            WITH SYSTEM_MODE
        ];
        System.assertEquals('Updated', portalContact.FirstName);
        System.assertEquals('updated.resident@example.test', portalContact.Email);
        System.assertEquals('09171111111', portalContact.Phone);
        System.assertEquals('456 Updated Street', portalContact.MailingStreet);
    }
}
