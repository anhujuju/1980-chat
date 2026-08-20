<script setup>
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAlert, useTrack } from 'dashboard/composables';
import { CAMPAIGN_TYPES } from 'shared/constants/campaign.js';
import { CAMPAIGNS_EVENTS } from 'dashboard/helper/AnalyticsHelper/events.js';

import WhatsAppCampaignForm from 'dashboard/components-next/Campaigns/Pages/CampaignPage/WhatsAppCampaign/WhatsAppCampaignForm.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const emit = defineEmits(['close']);

const store = useStore();
const { t } = useI18n();

const addCampaign = async campaignDetails => {
  try {
    await store.dispatch('campaigns/create', campaignDetails);

    useTrack(CAMPAIGNS_EVENTS.CREATE_CAMPAIGN, {
      type: CAMPAIGN_TYPES.ONE_OFF,
    });

    useAlert(t('CAMPAIGN.WHATSAPP.CREATE.FORM.API.SUCCESS_MESSAGE'));
  } catch (error) {
    const errorMessage =
      error?.response?.message ||
      t('CAMPAIGN.WHATSAPP.CREATE.FORM.API.ERROR_MESSAGE');
    useAlert(errorMessage);
  }
};

const handleSubmit = campaignDetails => {
  addCampaign(campaignDetails);
};

const handleClose = () => emit('close');
</script>

<template>
  <div
    role="dialog"
    aria-modal="true"
    class="tic-campaign-dialog fixed z-[10000] flex min-w-0 flex-col overflow-hidden rounded-xl border shadow-xl"
  >
    <div class="tic-campaign-dialog__header">
      <h3 class="m-0 text-base font-semibold text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.CREATE.TITLE') }}
      </h3>
      <Button
        ghost
        slate
        icon="i-lucide-x"
        type="button"
        @click="handleClose"
      />
    </div>
    <div class="tic-campaign-dialog__body">
      <WhatsAppCampaignForm @submit="handleSubmit" @cancel="handleClose" />
    </div>
  </div>
</template>

<style scoped>
.tic-campaign-dialog {
  top: 6.75rem;
  right: 1.5rem;
  width: min(32rem, calc(100vw - 3rem));
  max-height: calc(100dvh - 8.25rem);
  background: #071827;
  border-color: rgba(38, 217, 247, 0.28);
  color: #f8fafc;
}

.tic-campaign-dialog__header {
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: space-between;
  min-height: 4rem;
  padding: 0.75rem 1rem 0.75rem 1.5rem;
  border-bottom: 1px solid rgba(148, 234, 255, 0.16);
  background: #071827;
}

.tic-campaign-dialog__body {
  min-height: 0;
  padding: 1.25rem 1.5rem 0;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-gutter: stable;
}

:global(body:not(.dark)) .tic-campaign-dialog,
:global(body:not(.dark)) .tic-campaign-dialog__header {
  background: #ffffff;
  border-color: rgba(15, 23, 42, 0.14);
  color: #0f172a;
}

@media (max-width: 640px) {
  .tic-campaign-dialog {
    inset: 0.75rem;
    width: auto;
    max-height: calc(100dvh - 1.5rem);
  }

  .tic-campaign-dialog__body {
    padding-inline: 1rem;
  }
}
</style>
