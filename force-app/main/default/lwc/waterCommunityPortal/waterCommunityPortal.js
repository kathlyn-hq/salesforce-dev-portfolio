import { LightningElement } from 'lwc';
import getPortalContext from '@salesforce/apex/CommunityPortalRouterController.getPortalContext';
import adminPermission from '@salesforce/customPermission/Water_Portal_Administration';

export default class WaterCommunityPortal extends LightningElement {
    isLoading = true;
    isResident = false;
    isStaff = false;
    userName;
    errorMessage;
    selectedView;

    get showViewSwitcher() {
        return this.isStaff && Boolean(adminPermission);
    }

    get isResidentView() {
        return this.selectedView === 'resident';
    }

    get isStaffView() {
        return this.selectedView === 'staff';
    }

    get staffButtonVariant() {
        return this.isStaffView ? 'brand' : 'neutral';
    }

    get residentButtonVariant() {
        return this.isResidentView ? 'brand' : 'neutral';
    }

    async connectedCallback() {
        try {
            const context = await getPortalContext();
            this.isResident = context.isResident;
            this.isStaff = context.isStaff;
            this.userName = context.userName;
            this.selectedView = context.isResident ? 'resident' : 'staff';
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Your secure workspace could not be opened.';
        } finally {
            this.isLoading = false;
        }
    }

    handleStaffView() {
        this.selectedView = 'staff';
    }

    handleResidentView() {
        this.selectedView = 'resident';
    }
}
