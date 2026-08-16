trigger PaymentDefaults on Payment__c (before insert, before update) {
    WaterSystemRecordDefaults.preparePayments(Trigger.new, Trigger.isInsert ? null : Trigger.oldMap);
}
