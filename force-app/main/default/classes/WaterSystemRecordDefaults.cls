public class WaterSystemRecordDefaults {
    public static void prepareMeterReadings(List<Meter_Reading__c> readings) {
        Set<Id> connectionIds = new Set<Id>();
        for (Meter_Reading__c reading : readings) {
            if (reading.Water_Connection__c != null) {
                connectionIds.add(reading.Water_Connection__c);
            }
        }

        Map<Id, Meter_Reading__c> latestByConnection = new Map<Id, Meter_Reading__c>();
        if (!connectionIds.isEmpty()) {
            for (Meter_Reading__c existing : [
                SELECT Water_Connection__c, Reading_Date__c, Current_Reading__c
                FROM Meter_Reading__c
                WHERE Water_Connection__c IN :connectionIds
                ORDER BY Reading_Date__c DESC, CreatedDate DESC
            ]) {
                if (!latestByConnection.containsKey(existing.Water_Connection__c)) {
                    latestByConnection.put(existing.Water_Connection__c, existing);
                }
            }
        }

        for (Meter_Reading__c reading : readings) {
            if (reading.Read_By__c == null) {
                reading.Read_By__c = UserInfo.getUserId();
            }
            Meter_Reading__c latest = latestByConnection.get(reading.Water_Connection__c);
            if (reading.Previous_Reading__c == null) {
                reading.Previous_Reading__c = latest == null ? 0 : latest.Current_Reading__c;
            }
            if (reading.Water_Connection__c != null && reading.Current_Reading__c != null) {
                if (latest == null || reading.Reading_Date__c == null ||
                    latest.Reading_Date__c == null || reading.Reading_Date__c >= latest.Reading_Date__c) {
                    latestByConnection.put(reading.Water_Connection__c, reading);
                }
            }
        }
    }

    public static void prepareBillings(
        List<Billing__c> billings,
        Map<Id, Billing__c> priorBillings
    ) {
        Set<Id> readingIds = new Set<Id>();
        for (Billing__c billing : billings) {
            if (billing.Meter_Reading__c != null) {
                readingIds.add(billing.Meter_Reading__c);
            }
        }

        Map<Id, Meter_Reading__c> readingsById = readingIds.isEmpty()
            ? new Map<Id, Meter_Reading__c>()
            : new Map<Id, Meter_Reading__c>([
                SELECT Id, Water_Connection__c, Reading_Date__c, Consumption__c
                FROM Meter_Reading__c
                WHERE Id IN :readingIds
            ]);

        for (Billing__c billing : billings) {
            if (billing.Prepared_By__c == null) {
                billing.Prepared_By__c = UserInfo.getUserId();
            }
            Meter_Reading__c reading = readingsById.get(billing.Meter_Reading__c);
            if (reading != null) {
                if (priorBillings == null) {
                    billing.Water_Connection__c = reading.Water_Connection__c;
                } else if (billing.Water_Connection__c != reading.Water_Connection__c) {
                    billing.Meter_Reading__c.addError(
                        'The meter reading must belong to the billing record\'s existing water connection.'
                    );
                }
                billing.Consumption_Billed__c = reading.Consumption__c;
                if (billing.Billing_Period_End__c == null) {
                    billing.Billing_Period_End__c = reading.Reading_Date__c;
                }
            }
        }
    }

    public static void preparePayments(
        List<Payment__c> payments,
        Map<Id, Payment__c> priorPayments
    ) {
        for (Payment__c payment : payments) {
            if (payment.Payment_Date__c == null) {
                payment.Payment_Date__c = Date.today();
            }
            if (String.isBlank(payment.Payment_Status__c)) {
                payment.Payment_Status__c = 'Pending Review';
            }

            Payment__c priorPayment = priorPayments == null ? null : priorPayments.get(payment.Id);
            Boolean statusChanged = priorPayment == null ||
                priorPayment.Payment_Status__c != payment.Payment_Status__c;
            Boolean isReviewed = payment.Payment_Status__c == 'Verified' ||
                payment.Payment_Status__c == 'Rejected';

            if (statusChanged && isReviewed) {
                payment.Reviewed_By__c = UserInfo.getUserId();
                payment.Reviewed_At__c = System.now();
            }
            if (payment.Payment_Status__c == 'Verified' && payment.Received_By__c == null) {
                payment.Received_By__c = UserInfo.getUserId();
            } else if (payment.Payment_Status__c != 'Verified') {
                payment.Received_By__c = null;
            }
        }
    }

    public static void prepareServiceRequests(
        List<Service_Request__c> requests,
        Map<Id, Service_Request__c> priorRequests
    ) {
        Set<String> completedStatuses = new Set<String>{ 'Resolved', 'Closed' };
        for (Service_Request__c request : requests) {
            if (request.Date_Submitted__c == null) {
                request.Date_Submitted__c = Date.today();
            }
            if (String.isBlank(request.Status__c)) {
                request.Status__c = 'Submitted';
            }

            Service_Request__c priorRequest = priorRequests == null ? null : priorRequests.get(request.Id);
            Boolean isNowComplete = completedStatuses.contains(request.Status__c);
            Boolean wasComplete = priorRequest != null && completedStatuses.contains(priorRequest.Status__c);
            if (isNowComplete && !wasComplete && request.Date_Resolved__c == null) {
                request.Date_Resolved__c = Date.today();
            } else if (!isNowComplete && wasComplete) {
                request.Date_Resolved__c = null;
            }
        }
    }
}
