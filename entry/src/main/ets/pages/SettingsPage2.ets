import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';

// 严格定义后端写入返回接口
interface ConfigResponse {
  code: number;
  msg: string;
}

// 严格定义后端读取数据接口
interface DeviceConfigData {
  interval: number;
  mode: number;
}

interface ConfigFetchResponse {
  code: number;
  msg: string;
  data?: DeviceConfigData;
}

@Entry
@Component
struct SettingsPage {
  // --- 获取当前绑定的设备ID ---
  @State currentDeviceId: string = AppStorage.get('currentDeviceId') || '';

  // --- 控制面板状态 ---
  @State isSmoothMode: boolean = true; // 对应 mode: 1 (平滑) / 0 (最新值)
  @State isSyncing: boolean = false;

  // --- 硬件支持的上报间隔 (毫秒) ---
  private intervalValues: number[] = [3000, 10000, 20000, 30000, 60000, 300000];

  // 给用户看的直观文本
  private intervalOptions: SelectOption[] = [
    { value: '3秒/次' },
    { value: '10秒/次' },
    { value: '20秒/次' },
    { value: '30秒/次' },
    { value: '1分钟/次' },
    { value: '5分钟/次' }
  ];

  @State intervalIndex: number = 1;

  private serverSetUrl: string = '';
  private serverGetUrl: string = '';

  // ==========================================
  // 【生命周期】页面加载时自动从数据库拉取当前状态
  // ==========================================
  aboutToAppear() {
    this.fetchCurrentConfig();
  }

  async fetchCurrentConfig() {
    if (!this.currentDeviceId) return;

    this.isSyncing = true; // 开启右上角 loading 转圈
    let httpRequest = http.createHttp();

    try {
      let response = await httpRequest.request(this.serverGetUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "device_id": this.currentDeviceId },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as ConfigFetchResponse;

      if (resData.code === 200 && resData.data) {
        // 1. 同步平滑模式开关
        this.isSmoothMode = (resData.data.mode === 1);

        // 2. 匹配并同步通信频率下拉框
        let fetchedInterval = resData.data.interval;
        let matchedIndex = this.intervalValues.indexOf(fetchedInterval);

        if (matchedIndex !== -1) {
          this.intervalIndex = matchedIndex;
        } else {
          console.warn("未知的数据上传间隔:", fetchedInterval);
        }
      }
    } catch (e) {
      console.error("加载硬件配置失败");
    } finally {
      this.isSyncing = false;
      httpRequest.destroy();
    }
  }

  // ==========================================
  // 【核心交互】触发 PHP 接口并推送 MQTT 指令
  // ==========================================
  async syncConfigToDevice() {
    if (!this.currentDeviceId) {
      promptAction.showToast({ message: '未绑定宠物设备，无法下发配置' });
      return;
    }

    this.isSyncing = true;

    // 参数映射计算
    let targetMode = this.isSmoothMode ? 1 : 0;
    // 从数组中提取准确的毫秒数
    let targetInterval = this.intervalValues[this.intervalIndex];

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverSetUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: {
          "device_id": this.currentDeviceId,
          "interval": targetInterval,
          "mode": targetMode
        },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as ConfigResponse;

      if (resData.code === 200) {
        promptAction.showToast({ message: '✨ 配置已下发至设备' });
      } else {
        promptAction.showToast({ message: resData.msg || '配置更新失败' });
      }
    } catch (e) {
      promptAction.showToast({ message: '网络请求异常，请检查连接' });
    } finally {
      this.isSyncing = false;
      httpRequest.destroy();
    }
  }

  build() {
    Column() {
      // --- 1. 沉浸式顶部导航栏 ---
      Row() {
        Image($r('app.media.previous'))
          .width(24).height(24)
          .fillColor('#2E5C31')
          .objectFit(ImageFit.Contain)
          .onClick(() => router.back())

        Text("设备与偏好设置")
          .fontSize(20)
          .fontWeight(600)
          .margin({ left: 16 })
          .fontColor('#ff000000')

        Blank()

        if (this.isSyncing) {
          LoadingProgress().width(20).height(20).color('#439B47')
        }
      }
      .width('100%')
      .padding({ top: 45, bottom: 15, left: 20, right: 20 })
      .backgroundColor('#F7F9F8')
      .zIndex(10)

      Scroll() {
        Column({ space: 20 }) {

          // --- 卡片 1：硬件控制面板 ---
          Column() {
            Text("硬件控制")
              .fontSize(14).fontWeight(FontWeight.Bold).fontColor('#7F8C8D')
              .width('100%').padding({ left: 16, bottom: 8, top: 16 })

            // 配置项 1：平滑模式
            this.ToggleItem(
              "智能数据采样",
              "开启采样上传间隔均值，关闭只上传即时数据",
              $r('app.media.settings'),
              this.isSmoothMode,
              (isOn: boolean) => {
                this.isSmoothMode = isOn;
                this.syncConfigToDevice();
              }
            )

            this.CustomDivider()

            // 配置项 2：数据上报频率
            this.SelectIntervalItem()
          }
          .width('92%')
          .backgroundColor('#FFFFFF')
          .borderRadius(24)
          .shadow({ radius: 15, color: 'rgba(0,0,0,0.03)', offsetY: 6 })
          .clip(true)

          // --- 卡片 2：常规设置 ---
          Column() {
            Text("常规偏好")
              .fontSize(14).fontWeight(FontWeight.Bold).fontColor('#7F8C8D')
              .width('100%').padding({ left: 16, bottom: 8, top: 16 })

            this.StandardItem("宠物城市设置", "更改所在城市", $r('app.media.settings'), "pages/CitySettingsPage")
            this.CustomDivider()
            this.StandardItem("清理缓存", "释放本地存储空间", $r('app.media.settings'), "")
          }
          .width('92%')
          .backgroundColor('#FFFFFF')
          .borderRadius(24)
          .shadow({ radius: 15, color: 'rgba(0,0,0,0.03)', offsetY: 6 })
          .clip(true)

        }
        .width('100%')
        .padding({ bottom: 40, top: 10 })
      }
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F9F8')
  }

  // ==========================================
  // 【定制组件】下拉频率选择器
  // ==========================================
  @Builder SelectIntervalItem() {
    Row() {
      Stack() {
        Image($r('app.media.settings')).width(22).height(22).objectFit(ImageFit.Contain).fillColor('#60B664')
      }
      .width(44).height(44).backgroundColor('#F7F9F8').borderRadius(14).margin({ right: 16 })

      Column() {
        Text("数据通信频率").fontSize(16).fontColor('#202124').fontWeight(FontWeight.Medium)
        Text("控制设备通信间隔时间").fontSize(12).fontColor('#A0AAB2').margin({ top: 2 })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Select(this.intervalOptions)
        .selected(this.intervalIndex)
        .value(this.intervalOptions[this.intervalIndex].value.toString())
        .font({ size: 14, weight: 500 })
        .fontColor('#439B47')
        .selectedOptionFont({ size: 14, weight: 600 })
        .optionFont({ size: 14, weight: 400 })
        .backgroundColor('#F7F9F8')
        .borderRadius(12)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .onSelect((index: number) => {
          // 只在用户实际改变选项时下发请求，防止冗余调用
          if (this.intervalIndex !== index) {
            this.intervalIndex = index;
            this.syncConfigToDevice();
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor('#FFFFFF')
  }

  // ==========================================
  // 【定制组件】带 Google 风绿色药丸开关的 Item
  // ==========================================
  @Builder ToggleItem(title: string, desc: string, icon: Resource, isOn: boolean, onChange: (value: boolean) => void) {
    Row() {
      Stack() {
        Image(icon).width(22).height(22).objectFit(ImageFit.Contain).fillColor('#60B664')
      }
      .width(44).height(44).backgroundColor('#F7F9F8').borderRadius(14).margin({ right: 16 })

      Column() {
        Text(title).fontSize(16).fontColor('#202124').fontWeight(FontWeight.Medium)
        Text(desc).fontSize(12).fontColor('#A0AAB2').margin({ top: 2 })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor('#439B47')
        .switchPointColor('#FFFFFF')
        .onChange(onChange)
    }
    .width('100%')
    .padding({ left: 16, right: 20, top: 10, bottom: 10 })
    .backgroundColor('#FFFFFF')
  }

  // ==========================================
  // 【定制组件】标准的右箭头导航 Item
  // ==========================================
  @Builder StandardItem(title: string, desc: string, icon: Resource, url: string) {
    Row() {
      Stack() {
        Image(icon).width(22).height(22).objectFit(ImageFit.Contain).fillColor('#A0AAB2')
      }
      .width(44).height(44).backgroundColor('#F7F9F8').borderRadius(14).margin({ right: 16 })

      Column() {
        Text(title).fontSize(16).fontColor('#202124').fontWeight(FontWeight.Medium)
        Text(desc).fontSize(12).fontColor('#A0AAB2').margin({ top: 2 })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Image($r('app.media.previous'))
        .width(16).height(16)
        .fillColor('#C7C7CC')
        .rotate({ angle: 180 })
    }
    .width('100%')
    .padding({ left: 16, right: 20, top: 10, bottom: 10 })
    .backgroundColor('#FFFFFF')
    .onClick(() => {
      if (url) router.pushUrl({ url: url });
      else promptAction.showToast({ message: '功能开发中...' });
    })
  }

  @Builder CustomDivider() {
    Divider().margin({ left: 76, right: 20 }).color('#F2F2F2').strokeWidth(1)
  }
}