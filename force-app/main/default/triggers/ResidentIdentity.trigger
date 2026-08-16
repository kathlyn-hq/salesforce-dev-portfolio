trigger ResidentIdentity on Resident__c (after insert, after update) {
    ResidentIdentityService.ensurePortalIdentities(
        Trigger.new,
        Trigger.isInsert ? null : Trigger.oldMap
    );
}
