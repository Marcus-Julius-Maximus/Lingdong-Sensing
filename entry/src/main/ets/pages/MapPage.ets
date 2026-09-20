import { webview } from '@kit.ArkWeb';
import router from '@ohos.router';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { buffer } from '@kit.ArkTS';

@Entry
@Component
struct MapPage {
  controller: webview.WebviewController = new webview.WebviewController();
  @State isWebReady: boolean = false;
  @StorageLink('petPos') @Watch('onPetPosChange') petPos: number[] = [113.591664, 24.814131];


  onPetPosChange() {
    if (!this.isWebReady) return;
    this.updateMapPetLocation();
  }

  updateMapPetLocation() {

    if (this.isWebReady && this.petPos && this.petPos.length === 2) {
      try {
        const lng = this.petPos[0];
        const lat = this.petPos[1];
        this.controller.runJavaScript(`updatePetPos(${lng}, ${lat})`);
      } catch (e) {
        console.error("PET_LOG: updatePetPos运行失败");
      }
    }
  }

  async requestLocationPermission() {
    let atManager = abilityAccessCtrl.createAtManager();
    let context = getContext(this) as common.UIAbilityContext;
    try {
      let data = await atManager.requestPermissionsFromUser(context, [
        'ohos.permission.LOCATION',
        'ohos.permission.APPROXIMATELY_LOCATION'
      ]);
      if (data.authResults.length > 0 && data.authResults[0] === 0) {
        this.startLocationListener();
      }
    } catch (err) {
      console.error('权限申请过程出错');
    }
  }

  aboutToAppear() {
    this.requestLocationPermission();
  }

  aboutToDisappear() {
    this.isWebReady = false;
    try {
      geoLocationManager.off('locationChange');
      this.controller.runJavaScript(`if(window.destroyMap) { window.destroyMap(); }`);
    } catch (err) {
      console.warn("资源释放已拦截");
    }
  }

  startLocationListener() {
    let requestInfo: geoLocationManager.LocationRequest = {
      'priority': 0x203,
      'timeInterval': 3,
      'distanceInterval': 0
    };

    try {
      geoLocationManager.on('locationChange', requestInfo, (location) => {
        if (!this.isWebReady) return;

        const path = getContext(this).filesDir + '/usericon.png';
        const hasIcon = fs.accessSync(path);
        const cacheKey = new Date().getTime().toString();

        const jsStr = `if(window.updateUserPos) {
    window.updateUserPos(${location.longitude}, ${location.latitude}, ${hasIcon}, '${cacheKey}');
  }`;
        this.controller.runJavaScript(jsStr);
      });
    } catch (err) {
      console.error("启动定位监听异常");
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Web({ src: $rawfile('map.html'), controller: this.controller })
        .width('100%').height('100%')
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .onInterceptRequest((event) => {
          if (!event) return null;
          let url = event.request.getRequestUrl();


          if (url.startsWith('https://localresource/usericon.png')) {
            const path = getContext(this).filesDir + '/usericon.png';


            try {
              if (fs.accessSync(path)) {
                let file = fs.openSync(path, fs.OpenMode.READ_ONLY);
                let response = new WebResourceResponse();

                response.setResponseMimeType('image/png');
                response.setResponseCode(200);
                response.setResponseData(file.fd);


                return response;
              }
            } catch (err) {
              console.error("PET_LOG: 读取头像失败", JSON.stringify(err));
            }
          }
          return null;
        })
        .onPageEnd(() => {
          this.isWebReady = true;
          this.updateMapPetLocation();
        })
      Row() {
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.previous'))
            .width(24)
            .height(24)
        }
        .width(44)
        .height(44)
        .backgroundColor('#AAFFFFFF')
        .onClick(() => {
          router.back();
        })
        Blank()
      }
      .width('100%')
      .padding({ left: 20, top: 48 })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
  }
}