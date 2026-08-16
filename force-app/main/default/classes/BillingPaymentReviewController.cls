public with sharing class BillingPaymentReviewController {
    public class PendingPayment {
        @AuraEnabled public Id paymentId { get; set; }
        @AuraEnabled public String temporaryInvoice { get; set; }
        @AuraEnabled public String billNumber { get; set; }
        @AuraEnabled public String residentName { get; set; }
        @AuraEnabled public Date paymentDate { get; set; }
        @AuraEnabled public Decimal amount { get; set; }
        @AuraEnabled public String method { get; set; }
        @AuraEnabled public String reference { get; set; }
    }

    @AuraEnabled(cacheable=true)
    public static List<PendingPayment> getPendingPayments() {
        requireBillingPermission();

        List<Payment__c> payments = [
            SELECT Id, Name, Billing__c, Billing__r.Name,
                Billing__r.Water_Connection__r.Resident__r.Full_Name__c,
                Payment_Date__c, Amount_Paid__c, Payment_Method__c,
                Receipt_Number__c, Payment_Status__c
            FROM Payment__c
            WHERE Payment_Status__c = 'Pending Review'
            ORDER BY CreatedDate ASC
            LIMIT 500
        ];
        payments = (List<Payment__c>) Security.stripInaccessible(
            AccessType.READABLE,
            payments
        ).getRecords();

        List<PendingPayment> result = new List<PendingPayment>();
        for (Payment__c payment : payments) {
            PendingPayment item = new PendingPayment();
            item.paymentId = payment.Id;
            item.temporaryInvoice = payment.Name;
            item.billNumber = payment.Billing__r == null ? null : payment.Billing__r.Name;
            item.residentName = payment.Billing__r == null ||
                payment.Billing__r.Water_Connection__r == null ||
                payment.Billing__r.Water_Connection__r.Resident__r == null
                    ? null
                    : payment.Billing__r.Water_Connection__r.Resident__r.Full_Name__c;
            item.paymentDate = payment.Payment_Date__c;
            item.amount = payment.Amount_Paid__c;
            item.method = payment.Payment_Method__c;
            item.reference = payment.Receipt_Number__c;
            result.add(item);
        }
        return result;
    }

    @AuraEnabled
    public static void reviewPayment(Id paymentId, String decision) {
        requireBillingPermission();
        if (paymentId == null) {
            throw new AuraHandledException('Select a payment to review.');
        }
        if (decision != 'Verified' && decision != 'Rejected') {
            throw new AuraHandledException('Select Verify or Reject.');
        }
        if (!Schema.sObjectType.Payment__c.isUpdateable()) {
            throw new AuraHandledException('Your account cannot review payments.');
        }

        List<Payment__c> pendingPayments = [
            SELECT Id, Billing__c, Amount_Paid__c, Payment_Status__c
            FROM Payment__c
            WHERE Id = :paymentId
            FOR UPDATE
        ];
        if (pendingPayments.isEmpty() || pendingPayments[0].Payment_Status__c != 'Pending Review') {
            throw new AuraHandledException('This payment has already been reviewed.');
        }

        Payment__c payment = pendingPayments[0];
        Billing__c bill = [SELECT Balance__c FROM Billing__c WHERE Id = :payment.Billing__c];
        if (decision == 'Verified' && payment.Amount_Paid__c > bill.Balance__c) {
            throw new AuraHandledException(
                'The payment is greater than the bill’s current balance. Review the amount before verifying.'
            );
        }
        payment.Payment_Status__c = decision;
        payment.Reviewed_By__c = UserInfo.getUserId();
        payment.Reviewed_At__c = System.now();
        payment.Received_By__c = decision == 'Verified' ? UserInfo.getUserId() : null;
        payment.Review_Notes__c = decision == 'Verified'
            ? 'Payment receipt verified by billing staff.'
            : 'Payment submission rejected by billing staff.';
        // The custom permission authorizes this controlled review action. Keep the
        // audit fields read-only in the UI and let this method persist them.
        Database.update(payment, AccessLevel.SYSTEM_MODE);
    }

    private static void requireBillingPermission() {
        if (!FeatureManagement.checkPermission('Water_Portal_Billing') &&
            !FeatureManagement.checkPermission('Water_Portal_Administration')) {
            throw new AuraHandledException('Your staff role cannot review payments.');
        }
    }
}
