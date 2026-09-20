import router from '@ohos.router';
import { PixelCat } from './pixelcat';
import webview from '@ohos.web.webview';
import { InfoFloatingPanel } from './InfoFloatingPanel';
import { WeatherFloatCard } from './WeatherFloatCard';
import { PetFloatCard } from './PetFloatCard';
import { globalManager } from './utils/GlobalContext';
import { WeatherBackground } from './WeatherBackground';
import { preferences } from '@kit.ArkData';
import { promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { NotificationUtils } from './utils/NotificationUtils';
import { BusinessError } from '@kit.BasicServicesKit';
import common from '@ohos.app.ability.common';
import { PetAiChat } from "./PetAiChat"
import { MomentsTab } from './MomentsTab';

interface ProfileData {
  nickname?: string;
  bio?: string;
  avatar_url?: string;
}

interface ProfileResponse {
  code: number;
  msg: string;
  data?: ProfileData | null;
}

interface SimpleDeviceItem {
  device_id: string;
  is_active?: number | string;
}

interface SimpleDeviceListResponse {
  code: number;
  data?: Array<SimpleDeviceItem>;
}

@Entry
@Component
struct Index {
  private controller: TabsController = new TabsController();

  @State isLoggedIn: boolean = false;
  @State deviceName: string = "灵动感知";
  @State connectStatus: boolean = false;
  @State isAutoStarted: boolean = false;

  @StorageLink('battery') battery: number = 72;
  @StorageLink('stepCount') stepCount: number = 0;
  @StorageLink('ntcTemp') temp: number = 0;
  @StorageLink('humidity') humidity: number = 45;
  @StorageLink('isInsideFence') isInsideFence: boolean = true;
  @StorageLink('lastSyncTime') @Watch('onDataOrHeartbeatReceived') lastSyncTime: number = 0;

  @StorageLink('userName') userName: string = '游客';
  @StorageLink('userBio') userBio: string = '登录以体验完整功能';
  @StorageLink('userIcon') userIcon: string = '';

  @State findTip: string = "等待连接...";
  @State currentIndex: number = 0;

  @StorageLink('currentDeviceId') currentDeviceId: string = '';
  private watchtowerTimer: number = -1;

  // --- 极光流动动画状态 (详情页背景流通使用) ---
  @State greenPosX: string = '-30%';
  @State greenPosY: string = '-15%';
  @State bluePosX: string = '20%';
  @State bluePosY: string = '60%';

  async checkLoginStatus() {
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;

    if (!token) {
      this.isLoggedIn = false;
      this.findTip = "游客模式，数据暂不更新";
      AppStorage.setOrCreate('userName', '未登录');
      AppStorage.setOrCreate('userBio', '点击此处登录或注册');
      AppStorage.setOrCreate('userIcon', '');
      return false;
    } else {
      this.isLoggedIn = true;
      return true;
    }
  }

  onDataOrHeartbeatReceived() {
    this.connectStatus = true;
    const time = new Date().toLocaleTimeString();
    if (this.lastSyncTime > 0) {
      this.findTip = `● 设备在线 · 数据实时同步中 (${time})`;
      this.resetWatchtower();
    }
  }

  resetWatchtower() {
    clearTimeout(this.watchtowerTimer);
    this.watchtowerTimer = setTimeout(() => {
      this.connectStatus = false;
      this.findTip = "⚠️ 警告：链路异常或超时";
      this.isAutoStarted = false;
      this.startMqttService(true);
    }, 90000);
  }

  async startMqttService(force: boolean = false) {
    if (!this.isLoggedIn) return;
    if (!force && this.isAutoStarted) return;

    try {
      this.findTip = force ? "正在强制刷新链路..." : "正在建立初始连接...";
      if (!force) this.isAutoStarted = true;
      await globalManager.connectToServer(force);
    } catch (e) {
      this.findTip = "网络连接失败";
      if (!force) this.isAutoStarted = false;
    }
  }

  // 启动背景流通动画
  startAuroraAnimation() {
    animateTo({
      duration: 8000,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    }, () => {
      this.greenPosX = '-15%';
      this.greenPosY = '-5%';
      this.bluePosX = '5%';
      this.bluePosY = '50%';
    });
  }

  @Builder TabBuilder(title: string, targetIndex: number, icon: ResourceStr) {
    Column() {
      Stack() {
        if (this.currentIndex === targetIndex) {
          Rect()
            .width(56).height(30).radius(15)
            .fill('rgba(67, 155, 71, 0.15)')
            .transition(TransitionEffect.scale({ x: 0.6, y: 0.8 }).animation({ curve: Curve.Friction, duration: 300 }))
        }
        Image(icon)
          .width(24).height(24)
          .fillColor(this.currentIndex === targetIndex ? '#439B47' : '#A0AAB2')
          .objectFit(ImageFit.Contain)
          .scale({ x: this.currentIndex === targetIndex ? 1.1 : 1.0, y: this.currentIndex === targetIndex ? 1.1 : 1.0 })
          .animation({ duration: 300, curve: Curve.Friction })
      }
      .width(56).height(30).margin({ bottom: 4 })
      Text(title)
        .fontColor(this.currentIndex === targetIndex ? '#2E5C31' : '#A0AAB2')
        .fontSize(11)
        .fontWeight(this.currentIndex === targetIndex ? 600 : 400)
    }
    .width('100%').height(56).justifyContent(FlexAlign.Center).backgroundColor(Color.Transparent)
  }

  aboutToAppear() {
    webview.WebviewController.initializeWebEngine();
    globalManager.init(getContext(this) as common.UIAbilityContext);
    this.startAuroraAnimation(); // 注入背景动画

    (async () => {
      let loggedIn = await this.checkLoginStatus();

      if (loggedIn) {
        let pref = await preferences.getPreferences(getContext(this), 'user_store');
        let token = await pref.get('token', '') as string;
        let savedDeviceId = await pref.get('currentDeviceId', '') as string;

        if (!savedDeviceId) {
          let httpRequest = http.createHttp();
          try {
            let response = await httpRequest.request(
              '',
              {
                method: http.RequestMethod.POST,
                header: { 'Content-Type': 'application/json' },
                extraData: { "token": token },
                expectDataType: http.HttpDataType.OBJECT
              }
            );

            let resData = response.result as SimpleDeviceListResponse;
            if (resData.code === 200 && resData.data && resData.data.length > 0) {
              let activeDevice = resData.data.find(d => Number(d.is_active) === 1);
              savedDeviceId = activeDevice ? activeDevice.device_id : resData.data[0].device_id;
              await pref.put('currentDeviceId', savedDeviceId);
              await pref.flush();
            }
          } catch (e) { } finally { httpRequest.destroy(); }
        }

        if (savedDeviceId) { AppStorage.setOrCreate('currentDeviceId', savedDeviceId); }

        let httpRequestProfile = http.createHttp();
        try {
          let response = await httpRequestProfile.request(
            '',
            {
              method: http.RequestMethod.POST,
              header: { 'Content-Type': 'application/json' },
              extraData: { "token": token },
              expectDataType: http.HttpDataType.OBJECT
            }
          );
          let resData = response.result as ProfileResponse;
          if (resData.code === 200 && resData.data) {
            AppStorage.setOrCreate('userName', resData.data?.nickname || '铲屎官');
            AppStorage.setOrCreate('userBio', resData.data?.bio || '暂无介绍');
            if (resData.data?.avatar_url) AppStorage.setOrCreate('userIcon', resData.data.avatar_url);
          }
        } catch (e) { } finally { httpRequestProfile.destroy(); }

        this.startMqttService(false);
      } else {
        let path = getContext(this).filesDir + '/usericon.png';
        if (fs.accessSync(path)) AppStorage.setOrCreate('userIcon', 'file://' + path);
      }

      NotificationUtils.requestPermission();
    })();
  }

  onPageShow() {
    try { this.controller.preloadItems([2]).catch(() => {}); } catch (e) { }
    try { this.controller.preloadItems([3]).catch(() => {}); } catch (e) { }
    preferences.getPreferences(getContext(this), 'user_store').then((pref) => {
      pref.get('currentDeviceId', '').then((savedId) => {
        let id = savedId as string;
        if (id && this.currentDeviceId !== id) {
          this.currentDeviceId = id;
          AppStorage.setOrCreate('currentDeviceId', id);
        }
      });
    });

    if (this.isLoggedIn && !this.connectStatus && this.isAutoStarted) {
      this.startMqttService(true);
    }
  }

  // ==========================================
  // 【重构】谷歌风服务中心卡片按钮 (玻璃态)
  // ==========================================
  @Builder QuickButton(label: string, icon: Resource, iconColor: string, action: () => void) {
    Row() {
      Stack() {
        Circle().width(40).height(40).fill(iconColor).opacity(0.15)
        Image(icon)
          .width(22).height(22).objectFit(ImageFit.Contain).fillColor(iconColor)
      }.margin({ right: 16 })

      Text(label).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#202124')

      Blank()

      Image($r('app.media.previous')) // 复用返回键，翻转充当向右箭头
        .width(16).height(16).rotate({ angle: 180 }).fillColor('#C7C7CC')
    }
    .width('100%').height(72).padding({ left: 16, right: 20 })
    .backgroundColor('rgba(255, 255, 255, 0.65)')
    .backgroundBlurStyle(BlurStyle.Thin)
    .borderRadius(20)
    .border({ width: 1.5, color: 'rgba(255, 255, 255, 0.9)' })
    .shadow({ radius: 15, color: 'rgba(0,0,0,0.03)', offsetY: 4 })
    .margin({ bottom: 12 })
    .onClick(action)
  }

  build() {
    Column() {
      Tabs({ barPosition: BarPosition.End, controller: this.controller }) {

        // --- 0. 主页 ---
        TabContent() {
          Stack({ alignContent: Alignment.Top }) {
            WeatherBackground()
            if (this.isLoggedIn) { PixelCat({ onClickCat: () => { this.controller.changeIndex(1); } }) }
            InfoFloatingPanel()
            PetFloatCard()
            WeatherFloatCard()
          }
        }.tabBar(this.TabBuilder('主页', 0, $r('app.media.ic_tab_home')))

        // --- 1. 详情页 (已全面谷歌化 + 背景流通) ---
        TabContent() {
          Stack({ alignContent: Alignment.Top }) {

            // 底层极光流通背景
            Column().width('100%').height('100%').backgroundColor('#F7F9F8')
            Column()
              .width('120%').aspectRatio(1).position({ x: this.greenPosX, y: this.greenPosY })
              .radialGradient({ center: ['50%', '50%'], radius: '50%', colors: [['rgba(168, 224, 99, 0.45)', 0.0], ['rgba(168, 224, 99, 0.0)', 1.0]] })
            Column()
              .width('110%').aspectRatio(1).position({ x: this.bluePosX, y: this.bluePosY })
              .radialGradient({ center: ['50%', '50%'], radius: '50%', colors: [['rgba(86, 204, 242, 0.4)', 0.0], ['rgba(86, 204, 242, 0.0)', 1.0]] })

            Scroll() {
              Column() {
                // 顶部标题
                Text("智能中心")
                  .fontSize(24).fontWeight(FontWeight.Bold).fontColor('#2E5C31')
                  .width('100%').margin({ top: 40, bottom: 20, left: 24 })

                // 核心状态大卡片 (优化了质感与阴影)
                Column() {
                  Row() {
                    Column({ space: 5 }) {
                      Text(this.connectStatus ? "设备在线" : "正在尝试连接...").fontSize(14).fontColor(this.connectStatus ? '#CCFFFFFF' : '#FFCCCC')
                      Text(`电量 ${Math.round(this.battery)}%`).fontSize(30).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
                      Row() {
                        if (this.temp >= 39.1) {
                          Text("宠物状态危险").fontSize(14).fontWeight(FontWeight.Bold).fontColor('#ff000000').backgroundColor('rgba(255, 196, 3, 1.00)').padding({ left: 8, right: 8, top: 2, bottom: 2 }).borderRadius(10)
                        } else {
                          Text("宠物状态正常").fontSize(14).fontColor('#FFFFFF').backgroundColor('rgba(255, 255, 255, 0.2)').padding({ left: 8, right: 8, top: 2, bottom: 2 }).borderRadius(10)
                        }
                      }
                    }.alignItems(HorizontalAlign.Start)
                    Blank()
                    Column({ space: 8 }) {
                      Progress({ value: this.battery, total: 100, type: ProgressType.Ring }).width(65).color('#FFFFFF').style({ strokeWidth: 8 })
                    }.alignItems(HorizontalAlign.Center)
                  }.width('100%')

                  Divider().color('#20FFFFFF').margin({ top: 15, bottom: 15 })
                  Text(this.findTip).fontSize(13).fontColor(this.connectStatus ? '#E0FFFFFF' : '#FF9999').width('100%')
                }
                .width('92%').padding(25).borderRadius(24)
                .linearGradient({ angle: 135, colors: this.temp >= 39.1 ? [['#FF4D4F', 0.0], ['#ff030201', 1.0]] : [['#60B664', 0.0], ['#439B47', 1.0]] }) // 调整为更高级的 Google 绿
                .shadow({ radius: 20, color: this.temp >= 39.1 ? 'rgba(255, 77, 79, 0.4)' : 'rgba(67, 155, 71, 0.3)', offsetY: 8 })
                .margin({ bottom: 20 })

                // --- 智能家居入口 (替换步数) & 宠物体温 ---
                Row({ space: 15 }) {
                  // 新增：智能家居入口卡片 (玻璃态)
                  Column() {
                    Row() {
                      Text("智能家居").fontSize(14).fontColor('#7F8C8D').fontWeight(FontWeight.Medium)
                      Blank()
                      Image($r('app.media.device_light')) // ⚠️ 用你的设备图标
                        .width(22).height(22).objectFit(ImageFit.Contain).fillColor('#439B47')
                    }.width('100%').margin({ bottom: 12 })

                    Row() {
                      Text("全屋控制").fontSize(20).fontWeight(FontWeight.Bold).fontColor('#202124')
                    }.width('100%')
                  }
                  .layoutWeight(1).padding(16)
                  .backgroundColor('rgba(255, 255, 255, 0.65)')
                  .backgroundBlurStyle(BlurStyle.Thin)
                  .borderRadius(20)
                  .border({ width: 1.5, color: 'rgba(255, 255, 255, 0.9)' })
                  .shadow({ radius: 15, color: 'rgba(0,0,0,0.04)', offsetY: 4 })
                  .onClick(() => { router.pushUrl({ url: "pages/SmartHomePage" }); })

                  // 保留：宠物体温 (复用重构后的 HealthCardComponent)
                  HealthCardComponent({ title: "宠物体温", unit: "℃", color: this.temp > 39.1 ? '#FF3B30' : '#439B47', icon: $r('app.media.temp'), type: 'temp' })
                }.width('92%').margin({ bottom: 25 })

                // --- 谷歌风服务中心 ---
                Column() {
                  Text("服务中心")
                    .fontSize(16).fontWeight(FontWeight.Bold).fontColor('#7F8C8D')
                    .alignSelf(ItemAlign.Start).margin({ left: 10, bottom: 12 })

                  this.QuickButton("宠物地图", $r('app.media.search'), '#007DFF', () => {
                    if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                    router.push({ url: "pages/MapPage" });
                  })
                  this.QuickButton("历史轨迹", $r('app.media.destination'), '#34C759', () => {
                    if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                    router.push({ url: "pages/TrackPage" });
                  })
                  this.QuickButton("宠物围栏", $r('app.media.zoning'), '#F97316', () => {
                    if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                    router.push({ url: "pages/Fence" });
                  })
                  this.QuickButton("宠物健康", $r('app.media.medical_report'), '#8B5CF6', () => {
                    if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                    router.pushUrl({
                      url: "pages/HealthPage",
                      params: { temp: this.temp, stepCount: this.stepCount }
                    });
                  })

                  // 强制同步按钮 (弱化处理)
                  Row() {
                    Image($r('app.media.refresh_data'))
                      .width(18).height(18).margin({ right: 6 }).opacity(0.6).fillColor('#A0AAB2')
                    Text("强制同步数据链路")
                      .fontSize(13)
                      .fontColor('#A0AAB2')
                  }
                  .margin({ top: 15 })
                  .onClick(() => {
                    if (!this.isLoggedIn) { router.pushUrl({ url: "pages/LoginPage" }); } else { this.startMqttService(true); }
                  })
                }
                .width('92%')
              }.width('100%').padding({ bottom: 40 })
            }.edgeEffect(EdgeEffect.Spring)
          }
        }.tabBar(this.TabBuilder('详情', 1, $r('app.media.ic_tab_detail')))

        // --- 2. AI 助理 ---
        TabContent() {
          PetAiChat()
        }.tabBar(this.TabBuilder('', 2, $r('app.media.ic_tab_assistant')))

        // --- 3. 宠圈 ---
        TabContent() {
          MomentsTab({ isLoggedIn: this.isLoggedIn })
        }.tabBar(this.TabBuilder('宠圈', 3, $r('app.media.ic_tab_moments')))

        // --- 4. 我的 ---
        TabContent() {
          Column() {
            Text('我的')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .width('100%')
              .padding({ left: '4%' })
              .margin({ top: 50, bottom: 20, left: 24 });

            Row() {
              Image(this.userIcon || $rawfile('Marcus.png'))
                .width(64).height(64).borderRadius(32).border({ width: 2, color: '#F4F5F7' }).objectFit(ImageFit.Cover).margin({ right: 16 });

              Column() {
                Text(this.userName).fontSize(20).fontWeight(FontWeight.Bold).fontColor('#1A1A1A');
                Text(this.userBio).fontSize(13).fontColor('#8E8E93').margin({ top: 4 }).maxLines(1);
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)

              Image($r('app.media.previous'))
                .width(24).height(24).rotate({ angle: 180 }).fillColor('#C7C7CC')
            }
            .width('92%').padding(20).backgroundColor(Color.White).borderRadius(20).shadow({ radius: 20, color: 'rgba(0,0,0,0.03)', offsetY: 8 }).margin({ bottom: 25 })
            .onClick(() => {
              if (!this.isLoggedIn) { router.pushUrl({ url: "pages/LoginPage" }); } else { router.pushUrl({ url: "pages/UserPage" }); }
            });

            if (this.isLoggedIn) {
              Column() {
                SettingItemComponent({ title: "设备管理", value: this.currentDeviceId || '未选择', showDivider: true, onClickAction: () => { router.pushUrl({ url: "pages/DeviceManagerPage" }); } })
                SettingItemComponent({ title: "偏好设置", value: "", showDivider: true, onClickAction: () => { router.pushUrl({ url: "pages/SettingsPage2" }, router.RouterMode.Standard); } })
                SettingItemComponent({ title: "关于系统", value: "", showDivider: false, onClickAction: () => { router.push({ url: "pages/SettingsPage"}); } })
              }
              .width('92%').borderRadius(20).clip(true).shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 }).margin({ bottom: 20 })

              Column() {
                SettingItemComponent({
                  title: "退出登录", value: "", showDivider: false, isDestructive: true,
                  onClickAction: async () => {
                    let pref = await preferences.getPreferences(getContext(this), 'user_store');
                    await pref.clear();
                    await pref.flush();
                    globalManager.disconnect();
                    AppStorage.setOrCreate('currentDeviceId', '');
                    AppStorage.setOrCreate('battery', 0);
                    AppStorage.setOrCreate('temp', 0);
                    AppStorage.setOrCreate('humidity', 0);
                    AppStorage.setOrCreate('stepCount', 0);
                    AppStorage.setOrCreate('lastSyncTime', 0);
                    AppStorage.setOrCreate('userName', '游客');
                    AppStorage.setOrCreate('userBio', '登录以体验完整功能');
                    AppStorage.setOrCreate('userIcon', '');
                    this.isLoggedIn = false;
                    this.connectStatus = false;
                    this.isAutoStarted = false;
                    router.replaceUrl({ url: "pages/LoginPage" });
                  }
                })
              }
              .width('92%').borderRadius(20).clip(true).shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })

            } else {
              Column() {
                SettingItemComponent({ title: "立即登录 / 注册", value: "享完整体验", showDivider: true, onClickAction: () => { router.pushUrl({ url: "pages/LoginPage" }); } })
                SettingItemComponent({ title: "关于系统", value: "", showDivider: false, onClickAction: () => { router.push({ url: "pages/SettingsPage"}); } })
              }
              .width('92%').borderRadius(20).clip(true).shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
            }
          }
          .width('100%').height('100%').backgroundColor('#F7F9F8')
        }.tabBar(this.TabBuilder('我的', 4, $r('app.media.ic_tab_mine')))
      }
      .barMode(BarMode.Fixed).onChange((index: number) => { this.currentIndex = index; }).width('100%').height('100%')
      .barBackgroundColor('rgba(255, 255, 255, 0.9)')
      .divider({ strokeWidth: 0 })
      .scrollable(true)
    }
  }

  aboutToDisappear() {
    clearTimeout(this.watchtowerTimer);
  }
}

// ====================== 独立的组件 ======================

@Component
struct SettingItemComponent {
  @Prop title: string;
  @Prop value: string;
  @Prop showDivider: boolean = false;
  @Prop isDestructive: boolean = false;
  onClickAction: () => void = () => {};

  build() {
    Column() {
      Row() {
        Text(this.title).fontSize(16).fontWeight(this.isDestructive ? FontWeight.Medium : FontWeight.Normal).fontColor(this.isDestructive ? '#FF3B30' : '#2B2B2B')
        Blank()
        if (this.value) { Text(this.value).fontSize(14).fontColor('#8E8E93').margin({ right: 8 }) }
        if (!this.isDestructive) { Image($r('app.media.unprevious')).width(20).height(20).rotate({ angle: 180 }).fillColor('#D1D1D6') }
      }
      .width('100%').height(56).padding({ left: 20, right: 20 }).backgroundColor(Color.White)
      .onClick(() => { if (this.onClickAction) { this.onClickAction(); } })

      if (this.showDivider) {
        Divider().color('#F2F2F7').strokeWidth(1).margin({ left: 20, right: 20 })
      }
    }
  }
}

// 【重构】谷歌风卡片：毛玻璃质感
@Component
struct HealthCardComponent {
  @Prop title: string;
  @Prop unit: string;
  @Prop color: string;
  @Prop icon: Resource;
  @StorageLink('stepCount') stepCount: number = 0;
  @StorageLink('ntcTemp') temp: number = 0;
  @Prop type: 'step' | 'temp';

  build() {
    Column() {
      Row() {
        Text(this.title).fontSize(14).fontColor('#7F8C8D').fontWeight(FontWeight.Medium)
        Blank()
        Image(this.icon)
          .width(22).height(22).objectFit(ImageFit.Contain)
      }.width('100%').margin({ bottom: 12 })

      Row() {
        Text(this.type === 'step' ? this.stepCount.toString() : this.temp.toFixed(1))
          .fontSize(22).fontWeight(FontWeight.Bold).fontColor(this.color)
        Text(this.unit).fontSize(12).fontColor('#A0AAB2').margin({ left: 4, top: 8 })
      }.width('100%')
    }
    .layoutWeight(1).padding(16)
    .backgroundColor('rgba(255, 255, 255, 0.65)')
    .backgroundBlurStyle(BlurStyle.Thin)
    .borderRadius(20)
    .border({ width: 1.5, color: 'rgba(255, 255, 255, 0.9)' })
    .shadow({ radius: 15, color: 'rgba(0,0,0,0.04)', offsetY: 4 })
  }
}