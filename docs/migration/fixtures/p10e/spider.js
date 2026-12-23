import {Spider} from 'catvod';

const MEDIA = 'https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/gear1/prog_index.m3u8';

export default class extends Spider {
  constructor() {
    super();
    this.extValue = '';
  }

  init(extend) {
    try {
      this.extValue = JSON.parse(extend).source || '';
    } catch (e) {
      this.extValue = extend || '';
    }
  }

  item(name) {
    return {
      vod_id: 'p10e-js-1',
      vod_name: name || 'P10E FongMi JS 测试片',
      vod_pic: '',
      vod_remarks: this.extValue ? 'P10E ext:' + this.extValue : 'P10E JS',
      type_name: 'P10E FongMi JS',
      vod_year: '2026',
      vod_area: 'sandbox',
      vod_content: 'FongMi QuickJS fixture: ' + this.extValue,
      vod_play_from: 'js',
      vod_play_url: '第1集$' + MEDIA
    };
  }

  async homeContent(filter) {
    return {
      class: [{type_id: '1', type_name: 'P10E JS 分类'}],
      list: [this.item('P10E FongMi JS 测试片')]
    };
  }

  async homeVideoContent() {
    return {list: [this.item('P10E FongMi JS 推荐')]};
  }

  async categoryContent(tid, pg, filter, extend) {
    return {list: [this.item('P10E FongMi JS 分类结果')], page: 1, pagecount: 1, limit: 20, total: 1};
  }

  async detailContent(ids) {
    return {list: [this.item('P10E FongMi JS 详情')]};
  }

  async searchContent(key, quick, pg) {
    return {list: [this.item('P10E FongMi JS 搜索:' + key)]};
  }

  async playerContent(flag, id, vipFlags) {
    return {parse: 0, url: id, header: {}};
  }

  async liveContent(url) {
    return '#EXTM3U x-tvg-url="epg.xml"\n#EXTINF:-1 group-title="P10E JS",JS 直播\n' + MEDIA + '\n';
  }

  async manualVideoCheck() {
    return false;
  }

  async isVideoFormat(url) {
    return false;
  }

  async action(action) {
    return {};
  }

  async destroy() {
  }
}
