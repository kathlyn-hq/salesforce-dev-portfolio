trigger ServiceRequestDefaults on Service_Request__c (before insert, before update) {
    WaterSystemRecordDefaults.prepareServiceRequests(Trigger.new, Trigger.isUpdate ? Trigger.oldMap : null);
}
