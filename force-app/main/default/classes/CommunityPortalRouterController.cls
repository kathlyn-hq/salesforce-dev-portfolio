public with sharing class CommunityPortalRouterController {
    @TestVisible private static Boolean useTestContactId = false;
    @TestVisible private static Id testContactId;

    public class PortalContext {
        @AuraEnabled public Boolean isResident { get; set; }
        @AuraEnabled public Boolean isStaff { get; set; }
        @AuraEnabled public String userName { get; set; }
    }

    @AuraEnabled(cacheable=true)
    public static PortalContext getPortalContext() {
        Id contactId;
        if (Test.isRunningTest() && useTestContactId) {
            contactId = testContactId;
        } else {
            contactId = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()].ContactId;
        }

        PortalContext context = new PortalContext();
        context.isResident = contactId != null;
        context.isStaff = contactId == null;
        context.userName = UserInfo.getName();
        return context;
    }
}
