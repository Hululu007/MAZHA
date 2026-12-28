import {Spider} from 'catvod';

const MEDIA = 'https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8';

export default class extends Spider {
  item(name) {
    return {
      vod_id: 'p13-e2e-1',
      vod_name: name || 'P13 Spider 交互恢复夹具',
      vod_pic: '',
      vod_remarks: 'P13 E2E',
      type_name: 'P13 交互夹具',
      vod_year: '2026',
      vod_area: 'sandbox',
      vod_content: '真实 QuickJS Spider + host.dialog + 等待器 + Media3 的机制夹具',
      vod_play_from: 'js',
      vod_play_url: '第1集$' + MEDIA
    };
  }

  async homeContent(filter) {
    return {
      class: [{type_id: '1', type_name: 'P13 交互夹具'}],
      list: [this.item()]
    };
  }

  async homeVideoContent() {
    return {list: [this.item()]};
  }

  async categoryContent(tid, pg, filter, extend) {
    return {list: [this.item()], page: 1, pagecount: 1, limit: 20, total: 1};
  }

  async detailContent(ids) {
    return {list: [this.item()]};
  }

  async searchContent(key, quick, pg) {
    return {list: [this.item('P13 Spider 交互恢复夹具 ' + key)]};
  }

  async playerContent(flag, id, vipFlags) {
    const result = await this.dialog({
      title: 'P13 交互恢复 E2E',
      message: '确认后应直接恢复当前线路第 1 集，无需重新搜索或重选。',
      cancelable: false,
      buttons: [{id: 'confirm', label: '继续播放'}]
    });
    let answer = result;
    if (typeof answer === 'string') {
      try { answer = JSON.parse(answer || '{}'); } catch (e) { answer = {}; }
    }
    if (!answer || answer.button !== 'confirm') throw new Error('dialog not confirmed: ' + JSON.stringify(answer));
    return {parse: 0, url: id, header: {}};
  }

  async destroy() {}
}
