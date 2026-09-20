import router from '@ohos.router';
import web_webview from '@ohos.web.webview';
import http from '@ohos.net.http';

interface TrackPoint {
  lng: number;
  lat: number;
  time: string;
  battery: string;
}

@Entry
@Component
struct TrackPage {
  controller: web_webview.WebviewController = new web_webview.WebviewController();
  @StorageLink('petPos') @Watch('onPosChange') petPos: number[] = [113.591664, 24.814131];

  // 👇 修复 1：引入全局当前选中的设备 ID
  @StorageLink('currentDeviceId') currentDeviceId: string = '';

  onPosChange() {
    this.updateMapLocation();
  }

  updateMapLocation() {
    if (this.petPos && this.petPos.length === 2) {
      const lng = this.petPos[0];
      const lat = this.petPos[1];
      this.controller.runJavaScript(`updatePetLocation(${lng}, ${lat})`);
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {

      Web({ src: $rawfile('track_map.html'), controller: this.controller })
        .onPageEnd(() => {
          this.updateMapLocation();
        })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .databaseAccess(true)
        .mixedMode(MixedMode.All)
        .width('100%')
        .height('100%')
        .expandSafeArea([0], [0, 1])


      Row() {
        Button() {
          Image($r('app.media.previous')).width(24).height(24)
        }
        .width(44)
        .height(44)
        .backgroundColor('#AAFFFFFF')
        .borderRadius(22)
        .onClick(() => router.back())

        Blank()
      }
      .width('100%')
      .padding({ left: 20, top: 48 })
      .hitTestBehavior(HitTestMode.Transparent)


      Column({ space: 12 }) {
        Row({ space: 15 }) {
          Button("获取数据")
            .layoutWeight(1)
            .height(48)
            .borderRadius(12)
            .backgroundColor('#007DFF')
            .fontSize(16)
            .onClick(() => {
              this.loadAdvancedData();
            })

          Button("播放回放")
            .layoutWeight(1)
            .height(48)
            .borderRadius(12)
            .backgroundColor('#34C759')
            .fontSize(16)
            .onClick(() => {
              this.startPlayback();
            })
        }
        .width('90%')
        .margin({ bottom: 40 })
      }
      .width('100%')
      .position({ x: 0, y: '100%' })
      .translate({ y: '-100%' })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
  }


  loadAdvancedData() {
    // 增加一个非空拦截，以防还没选设备就点了获取
    if (!this.currentDeviceId) {
      console.error("未选中任何设备！");
      return;
    }

    let httpRequest = http.createHttp();
    // 👇 修复 2：使用反引号(Esc下面的那个键)进行字符串插值
    const url = ``;

    httpRequest.request(url, { method: http.RequestMethod.GET, expectDataType: http.HttpDataType.STRING }, (err, data) => {
      if (!err) {
        try {
          const trackData: TrackPoint[] = JSON.parse(data.result as string);
          if (trackData.length > 0) {
            const jsonStr = JSON.stringify(trackData);
            this.controller.runJavaScript(`drawAdvancedTrack('${jsonStr}')`);
          }
        } catch (e) {
          console.error('JSON Error');
        }
      }
      httpRequest.destroy();
    });
  }

  startPlayback() {
    this.controller.runJavaScript(`startPlayback()`);
  }
}