import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getPortalData from '@salesforce/apex/ResidentWaterPortalController.getPortalData';
import submitServiceRequest from '@salesforce/apex/ResidentWaterPortalController.submitServiceRequest';
import submitPayment from '@salesforce/apex/ResidentWaterPortalController.submitPayment';

const READING_COLUMNS = [
    { label: 'Connection', fieldName: 'connectionName', type: 'text' },
    { label: 'Reading date', fieldName: 'Reading_Date__c', type: 'date-local' },
    { label: 'Previous', fieldName: 'Previous_Reading__c', type: 'number' },
    { label: 'Current', fieldName: 'Current_Reading__c', type: 'number' },
    { label: 'Consumption', fieldName: 'Consumption__c', type: 'number' }
];

const BILLING_COLUMNS = [
    { label: 'Bill', fieldName: 'Name', type: 'text' },
    { label: 'Period start', fieldName: 'Billing_Period_Start__c', type: 'date-local' },
    { label: 'Period end', fieldName: 'Billing_Period_End__c', type: 'date-local' },
    { label: 'Amount due', fieldName: 'Amount_Due__c', type: 'currency', typeAttributes: { currencyCode: 'PHP' } },
    { label: 'Paid', fieldName: 'Total_Paid__c', type: 'currency', typeAttributes: { currencyCode: 'PHP' } },
    { label: 'Balance', fieldName: 'Balance__c', type: 'currency', typeAttributes: { currencyCode: 'PHP' } },
    { label: 'Due date', fieldName: 'Due_Date__c', type: 'date-local' },
    { label: 'Status', fieldName: 'Status__c', type: 'text' }
];

const PAYMENT_COLUMNS = [
    { label: 'Temporary invoice', fieldName: 'Name', type: 'text' },
    { label: 'Receipt', fieldName: 'Receipt_Number__c', type: 'text' },
    { label: 'Bill', fieldName: 'billingName', type: 'text' },
    { label: 'Payment date', fieldName: 'Payment_Date__c', type: 'date-local' },
    { label: 'Amount', fieldName: 'Amount_Paid__c', type: 'currency', typeAttributes: { currencyCode: 'PHP' } },
    { label: 'Method', fieldName: 'Payment_Method__c', type: 'text' },
    { label: 'Review status', fieldName: 'Payment_Status__c', type: 'text' },
    { label: 'Reviewed', fieldName: 'Reviewed_At__c', type: 'date' }
];

const REQUEST_COLUMNS = [
    { label: 'Request', fieldName: 'Name', type: 'text' },
    { label: 'Submitted', fieldName: 'Date_Submitted__c', type: 'date-local' },
    { label: 'Type', fieldName: 'Type__c', type: 'text' },
    { label: 'Description', fieldName: 'Description__c', type: 'text', wrapText: true },
    { label: 'Status', fieldName: 'Status__c', type: 'text' },
    { label: 'Resolution', fieldName: 'Resolution__c', type: 'text', wrapText: true }
];

const DOCUMENT_COLUMNS = [
    { label: 'Document', fieldName: 'Name', type: 'text' },
    { label: 'Type', fieldName: 'Document_Type__c', type: 'text' },
    { label: 'Date', fieldName: 'Document_Date__c', type: 'date-local' },
    { label: 'Reference', fieldName: 'Reference_Number__c', type: 'text' },
    { label: 'Description', fieldName: 'Description__c', type: 'text', wrapText: true }
];

export default class ResidentWaterPortal extends LightningElement {
    residentName = 'Resident';
    connections = [];
    readings = [];
    billings = [];
    payments = [];
    serviceRequests = [];
    documents = [];
    isLoading = true;
    isSubmitting = false;
    errorMessage;
    showRequestForm = false;
    showPaymentForm = false;
    requestType = 'Other';
    selectedConnectionId;
    requestDescription = '';
    activeTab = 'connections';
    selectedBillingId;
    paymentAmount;
    paymentMethod = 'GCash';
    paymentReference = '';

    readingColumns = READING_COLUMNS;
    billingColumns = BILLING_COLUMNS;
    paymentColumns = PAYMENT_COLUMNS;
    requestColumns = REQUEST_COLUMNS;
    documentColumns = DOCUMENT_COLUMNS;

    connectedCallback() {
        this.loadData();
    }

    async loadData() {
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            const data = await getPortalData();
            this.residentName = data.residentName || 'Resident';
            this.connections = data.connections || [];
            this.readings = (data.readings || []).map((item) => ({ ...item, connectionName: item.Water_Connection__r?.Name }));
            this.billings = data.billings || [];
            this.payments = (data.payments || []).map((item) => ({ ...item, billingName: item.Billing__r?.Name }));
            this.serviceRequests = data.serviceRequests || [];
            this.documents = data.documents || [];
            this.selectedConnectionId = this.connections[0]?.Id;
        } catch (error) {
            this.errorMessage = this.getErrorMessage(error);
        } finally {
            this.isLoading = false;
        }
    }

    get hasData() { return !this.isLoading && !this.errorMessage; }
    get hasConnections() { return this.connections.length > 0; }
    get hasReadings() { return this.readings.length > 0; }
    get hasBillings() { return this.billings.length > 0; }
    get hasPayments() { return this.payments.length > 0; }
    get hasRequests() { return this.serviceRequests.length > 0; }
    get hasDocuments() { return this.documents.length > 0; }
    get hasOutstandingBills() { return this.outstandingBillOptions.length > 0; }
    get noOutstandingBills() { return !this.hasOutstandingBills; }
    get noConnections() { return !this.hasConnections || this.isNewConnection; }
    get connectionCount() { return this.connections.length; }
    get outstandingBalance() { return this.billings.reduce((sum, bill) => sum + (bill.Balance__c || 0), 0); }
    get paidBillCount() { return this.billings.filter((bill) => bill.Status__c === 'Paid').length; }
    get openRequestCount() { return this.serviceRequests.filter((request) => !['Resolved', 'Closed', 'Cancelled'].includes(request.Status__c)).length; }
    get isNewConnection() { return this.requestType === 'New Connection'; }
    get connectionRequired() { return !this.isNewConnection; }

    get outstandingBillOptions() {
        return this.billings
            .filter((bill) => (bill.Balance__c || 0) > 0)
            .map((bill) => ({
                label: `${bill.Name} — PHP ${Number(bill.Balance__c).toFixed(2)} balance`,
                value: bill.Id
            }));
    }

    get residentPaymentMethodOptions() {
        return ['GCash', 'PayMaya', 'QR Code'].map((value) => ({ label: value, value }));
    }

    get connectionCards() {
        return this.connections.map((connection) => ({
            ...connection,
            purokLabel: connection.Purok__c || 'Not specified',
            statusClass: `status-pill status-${(connection.Status__c || '').toLowerCase().replaceAll(' ', '-')}`
        }));
    }

    get connectionOptions() {
        return this.connections.map((connection) => ({
            label: `${connection.Meter_Number__c} — ${connection.Service_Address__c}`,
            value: connection.Id
        }));
    }

    get requestTypeOptions() {
        return ['Leak', 'No Water', 'New Connection', 'Repair', 'Billing Concern', 'Other']
            .map((value) => ({ label: value, value }));
    }

    openRequestForm() {
        this.requestType = 'Other';
        this.requestDescription = '';
        this.selectedConnectionId = this.connections[0]?.Id;
        this.showRequestForm = true;
    }

    closeRequestForm() { this.showRequestForm = false; }
    openPaymentForm() {
        this.selectedBillingId = this.outstandingBillOptions[0]?.value;
        this.paymentAmount = undefined;
        this.paymentMethod = 'GCash';
        this.paymentReference = '';
        this.showPaymentForm = true;
    }
    closePaymentForm() { this.showPaymentForm = false; }
    handleConnectionChange(event) { this.selectedConnectionId = event.detail.value; }
    handleDescriptionChange(event) { this.requestDescription = event.detail.value; }
    handleRequestTypeChange(event) {
        this.requestType = event.detail.value;
        if (this.isNewConnection) this.selectedConnectionId = undefined;
        else this.selectedConnectionId = this.selectedConnectionId || this.connections[0]?.Id;
    }
    handleBillingChange(event) { this.selectedBillingId = event.detail.value; }
    handlePaymentAmountChange(event) { this.paymentAmount = event.detail.value; }
    handlePaymentMethodChange(event) { this.paymentMethod = event.detail.value; }
    handlePaymentReferenceChange(event) { this.paymentReference = event.detail.value; }

    async submitRequest() {
        const inputs = [...this.template.querySelectorAll('lightning-combobox, lightning-textarea')];
        if (!inputs.reduce((valid, input) => input.reportValidity() && valid, true)) return;

        this.isSubmitting = true;
        try {
            await submitServiceRequest({
                connectionId: this.isNewConnection ? null : this.selectedConnectionId,
                requestType: this.requestType,
                description: this.requestDescription
            });
            this.dispatchEvent(new ShowToastEvent({ title: 'Request submitted', message: 'The service desk received your concern.', variant: 'success' }));
            this.showRequestForm = false;
            this.activeTab = 'requests';
            await this.loadData();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Request not submitted', message: this.getErrorMessage(error), variant: 'error' }));
        } finally {
            this.isSubmitting = false;
        }
    }

    async submitPaymentDetails() {
        const inputs = [...this.template.querySelectorAll('.payment-input')];
        if (!inputs.reduce((valid, input) => input.reportValidity() && valid, true)) return;

        this.isSubmitting = true;
        try {
            await submitPayment({
                billingId: this.selectedBillingId,
                amount: this.paymentAmount,
                paymentMethod: this.paymentMethod,
                paymentReference: this.paymentReference
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Temporary invoice created',
                message: 'Your payment is pending review by billing staff.',
                variant: 'success'
            }));
            this.showPaymentForm = false;
            this.activeTab = 'billing';
            await this.loadData();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Payment not submitted',
                message: this.getErrorMessage(error),
                variant: 'error'
            }));
        } finally {
            this.isSubmitting = false;
        }
    }

    getErrorMessage(error) {
        return error?.body?.message || error?.message || 'Something went wrong while loading your account.';
    }
}
