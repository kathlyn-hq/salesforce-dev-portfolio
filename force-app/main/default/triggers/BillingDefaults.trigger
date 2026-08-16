trigger BillingDefaults on Billing__c (before insert, before update) {
    WaterSystemRecordDefaults.prepareBillings(Trigger.new, Trigger.isUpdate ? Trigger.oldMap : null);
}
