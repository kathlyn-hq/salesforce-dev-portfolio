@IsTest
private class CommunityPortalRouterControllerTest {
    @IsTest
    static void identifiesInternalStaff() {
        CommunityPortalRouterController.useTestContactId = true;
        CommunityPortalRouterController.testContactId = null;
        CommunityPortalRouterController.PortalContext context =
            CommunityPortalRouterController.getPortalContext();
        System.assert(context.isStaff);
        System.assertEquals(false, context.isResident);
    }

    @IsTest
    static void identifiesContactLinkedResident() {
        Account residentAccount = new Account(Name = 'Router Test Household');
        insert residentAccount;
        Contact residentContact = new Contact(
            AccountId = residentAccount.Id,
            LastName = 'Router Resident'
        );
        insert residentContact;

        CommunityPortalRouterController.useTestContactId = true;
        CommunityPortalRouterController.testContactId = residentContact.Id;
        CommunityPortalRouterController.PortalContext context =
            CommunityPortalRouterController.getPortalContext();
        System.assert(context.isResident);
        System.assertEquals(false, context.isStaff);
    }
}
