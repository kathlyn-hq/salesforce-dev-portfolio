import { api, LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import meterPermission from '@salesforce/customPermission/Water_Portal_Meter_Reading';
import billingPermission from '@salesforce/customPermission/Water_Portal_Billing';
import servicePermission from '@salesforce/customPermission/Water_Portal_Service_Desk';
import recordsPermission from '@salesforce/customPermission/Water_Portal_Records';
import adminPermission from '@salesforce/customPermission/Water_Portal_Administration';
import getPendingPayments from '@salesforce/apex/BillingPaymentReviewController.getPendingPayments';
import reviewPayment from '@salesforce/apex/BillingPaymentReviewController.reviewPayment';

export default class StaffWaterPortal extends LightningElement {
    @api userName;
    billingSections = ['review', 'bill', 'payment'];
    pendingPayments = [];
    isLoadingPayments = false;
    isReviewingPayment = false;

    meterReadingFields = ['Water_Connection__c', 'Reading_Date__c', 'Current_Reading__c', 'Reader_Notes__c'];
    billingFields = ['Meter_Reading__c', 'Billing_Period_Start__c', 'Billing_Period_End__c', 'Amount_Due__c', 'Due_Date__c'];
    paymentFields = ['Billing__c', 'Amount_Paid__c', 'Receipt_Number__c', 'Payment_Method__c', 'Notes__c'];
    serviceRequestFields = ['Resident__c', 'Water_Connection__c', 'Type__c', 'Description__c', 'Assigned_To__c', 'Status__c', 'Resolution__c'];
    residentFields = ['First_Name__c', 'Middle_Name__c', 'Last_Name__c', 'Mobile_Number__c', 'Email__c', 'Service_Address__c', 'Purok__c', 'Status__c', 'Date_Registered__c', 'Notes__c'];
    documentFields = ['Document_Type__c', 'Water_Resident__c', 'Water_Connection__c', 'Document_Date__c', 'Reference_Number__c', 'Description__c'];
    connectionFields = ['Resident__c', 'Meter_Number__c', 'Service_Address__c', 'Purok__c', 'Connection_Date__c', 'Status__c', 'Notes__c'];

    get canReadMeters() { return Boolean(meterPermission || adminPermission); }
    get canBill() { return Boolean(billingPermission || adminPermission); }
    get canHandleRequests() { return Boolean(servicePermission || adminPermission); }
    get canManageRecords() { return Boolean(recordsPermission || adminPermission); }
    get canAdminister() { return Boolean(adminPermission); }
    get hasNoRole() {
        return !(this.canReadMeters || this.canBill || this.canHandleRequests || this.canManageRecords || this.canAdminister);
    }
    get hasPendingPayments() { return this.pendingPayments.length > 0; }
    get pendingPaymentCount() { return this.pendingPayments.length; }

    connectedCallback() {
        if (this.canBill) this.loadPendingPayments();
    }

    async loadPendingPayments() {
        this.isLoadingPayments = true;
        try {
            this.pendingPayments = await getPendingPayments();
        } catch (error) {
            this.showToast('Payment queue unavailable', this.getErrorMessage(error), 'error');
        } finally {
            this.isLoadingPayments = false;
        }
    }

    async handlePaymentReview(event) {
        const paymentId = event.currentTarget.dataset.paymentId;
        const decision = event.currentTarget.dataset.decision;
        this.isReviewingPayment = true;
        try {
            await reviewPayment({
                paymentId,
                decision
            });
            this.showToast(
                decision === 'Verified' ? 'Payment verified' : 'Payment rejected',
                'The resident payment status and bill balance have been updated.',
                'success'
            );
            await this.loadPendingPayments();
        } catch (error) {
            this.showToast('Payment not reviewed', this.getErrorMessage(error), 'error');
        } finally {
            this.isReviewingPayment = false;
        }
    }

    handleSuccess(event) {
        this.showToast('Saved', 'Record ' + event.detail.id + ' was saved successfully.', 'success');
        if (this.canBill) this.loadPendingPayments();
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    getErrorMessage(error) {
        return error?.body?.message || error?.message || 'Something went wrong.';
    }
}
