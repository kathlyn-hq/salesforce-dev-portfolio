trigger MeterReadingDefaults on Meter_Reading__c (before insert) {
    WaterSystemRecordDefaults.prepareMeterReadings(Trigger.new);
}
