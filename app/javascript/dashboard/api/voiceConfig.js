/* global axios */
import ApiClient from './ApiClient';

class VoiceAPI extends ApiClient {
  constructor() {
    super('voice_config', { accountScoped: true });
  }

  getVoiceConfig() {
    return axios.get(this.url);
  }
}

export default new VoiceAPI();
