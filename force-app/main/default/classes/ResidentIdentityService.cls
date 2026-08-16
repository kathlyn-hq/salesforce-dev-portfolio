public class ResidentIdentityService {
    @TestVisible private static Boolean isRunning = false;

    public static void ensurePortalIdentities(
        List<Resident__c> residents,
        Map<Id, Resident__c> priorResidents
    ) {
        if (isRunning || residents.isEmpty()) {
            return;
        }
        isRunning = true;
        try {
            createMissingIdentities(residents);
            if (priorResidents != null) {
                syncExistingContacts(residents, priorResidents);
            }
        } finally {
            isRunning = false;
        }
    }

    private static void createMissingIdentities(List<Resident__c> residents) {
        List<Resident__c> residentsWithoutContact = new List<Resident__c>();
        List<Account> householdAccounts = new List<Account>();
        for (Resident__c resident : residents) {
            if (resident.Portal_Contact__c == null) {
                residentsWithoutContact.add(resident);
                householdAccounts.add(new Account(
                    Name = buildResidentName(resident) + ' — Portal Household'
                ));
            }
        }
        if (residentsWithoutContact.isEmpty()) {
            return;
        }

        Database.insert(householdAccounts, AccessLevel.SYSTEM_MODE);
        List<Contact> portalContacts = new List<Contact>();
        for (Integer index = 0; index < residentsWithoutContact.size(); index++) {
            Resident__c resident = residentsWithoutContact[index];
            portalContacts.add(new Contact(
                AccountId = householdAccounts[index].Id,
                FirstName = resident.First_Name__c,
                LastName = resident.Last_Name__c,
                Email = resident.Email__c,
                Phone = resident.Mobile_Number__c,
                MailingStreet = resident.Service_Address__c
            ));
        }
        Database.insert(portalContacts, AccessLevel.SYSTEM_MODE);

        List<Resident__c> identityLinks = new List<Resident__c>();
        for (Integer index = 0; index < residentsWithoutContact.size(); index++) {
            identityLinks.add(new Resident__c(
                Id = residentsWithoutContact[index].Id,
                Portal_Account__c = householdAccounts[index].Id,
                Portal_Contact__c = portalContacts[index].Id
            ));
        }
        // These links are intentionally hidden from staff. The trigger owns them,
        // so persist them in system mode instead of requiring staff field access.
        Database.update(identityLinks, AccessLevel.SYSTEM_MODE);
    }

    private static void syncExistingContacts(
        List<Resident__c> residents,
        Map<Id, Resident__c> priorResidents
    ) {
        List<Contact> contactsToUpdate = new List<Contact>();
        for (Resident__c resident : residents) {
            Resident__c priorResident = priorResidents.get(resident.Id);
            if (priorResident == null || resident.Portal_Contact__c == null ||
                resident.Portal_Contact__c != priorResident.Portal_Contact__c) {
                continue;
            }
            Boolean identityChanged = resident.First_Name__c != priorResident.First_Name__c ||
                resident.Last_Name__c != priorResident.Last_Name__c ||
                resident.Email__c != priorResident.Email__c ||
                resident.Mobile_Number__c != priorResident.Mobile_Number__c ||
                resident.Service_Address__c != priorResident.Service_Address__c;
            if (identityChanged) {
                contactsToUpdate.add(new Contact(
                    Id = resident.Portal_Contact__c,
                    FirstName = resident.First_Name__c,
                    LastName = resident.Last_Name__c,
                    Email = resident.Email__c,
                    Phone = resident.Mobile_Number__c,
                    MailingStreet = resident.Service_Address__c
                ));
            }
        }
        if (!contactsToUpdate.isEmpty()) {
            Database.update(contactsToUpdate, AccessLevel.SYSTEM_MODE);
        }
    }

    private static String buildResidentName(Resident__c resident) {
        List<String> parts = new List<String>();
        if (!String.isBlank(resident.First_Name__c)) parts.add(resident.First_Name__c.trim());
        if (!String.isBlank(resident.Middle_Name__c)) parts.add(resident.Middle_Name__c.trim());
        parts.add(resident.Last_Name__c.trim());
        return String.join(parts, ' ');
    }
}
