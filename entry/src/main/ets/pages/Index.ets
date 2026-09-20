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

  // 核心身份状态控制，默认是游客（false）
  @State isLoggedIn: boolean = false;

  @State deviceName: string = "灵动感知";
  @State connectStatus: boolean = false;
  @State isAutoStarted: boolean = false;

  @StorageLink('battery') battery: number = 72;
  @StorageLink('stepCount') stepCount: number = 0;
  @StorageLink('ntcTemp') temp: number = 38.0;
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

  @Builder TabBuilder(title: string, targetIndex: number, icon: ResourceStr) {
    Column() {
      Stack() {
        if (this.currentIndex === targetIndex) {
          Rect()
            .width(56)
            .height(30)
            .radius(15)
            .fill('rgba(67, 155, 71, 0.15)')
            .transition(TransitionEffect.scale({ x: 0.6, y: 0.8 }).animation({ curve: Curve.Friction, duration: 300 }))
        }

        Image(icon)
          .width(24)
          .height(24)
          .fillColor(this.currentIndex === targetIndex ? '#439B47' : '#A0AAB2')
          .objectFit(ImageFit.Contain)
          .scale({ x: this.currentIndex === targetIndex ? 1.1 : 1.0, y: this.currentIndex === targetIndex ? 1.1 : 1.0 })
          .animation({ duration: 300, curve: Curve.Friction })
      }
      .width(56)
      .height(30)
      .margin({ bottom: 4 })

      Text(title)
        .fontColor(this.currentIndex === targetIndex ? '#2E5C31' : '#A0AAB2')
        .fontSize(11)
        .fontWeight(this.currentIndex === targetIndex ? 600 : 400)
    }
    .width('100%')
    .height(56)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Color.Transparent)
  }

  aboutToAppear() {
    webview.WebviewController.initializeWebEngine();
    globalManager.init(getContext(this) as common.UIAbilityContext);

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
          } catch (e) {
          } finally {
            httpRequest.destroy();
          }
        }

        if (savedDeviceId) {
          AppStorage.setOrCreate('currentDeviceId', savedDeviceId);
        }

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
            if (resData.data?.avatar_url) {
              AppStorage.setOrCreate('userIcon', resData.data.avatar_url);
            }
          }
        } catch (e) {
          AppStorage.setOrCreate('userName', await pref.get('name', '铲屎官') as string);
        } finally {
          httpRequestProfile.destroy();
        }

        this.startMqttService(false);
      } else {
        let path = getContext(this).filesDir + '/usericon.png';
        if (fs.accessSync(path)) {
          AppStorage.setOrCreate('userIcon', 'file://' + path);
        } else {
          AppStorage.setOrCreate('userIcon', '');
        }
      }

      NotificationUtils.requestPermission();
    })();
  }

  onPageShow() {
    try {
      this.controller.preloadItems([2]).catch(() => {});
      this.controller.preloadItems([3]).catch(() => {});
    } catch (e) { }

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

  @Builder QuickButton(label: string, icon: Resource, bgColor: string, iconColor: string, action: () => void) {
    Row() {
      Stack() {
        Circle().width(40).height(40).fill(iconColor).opacity(0.1)
        Image(icon)
          .width(30)
          .height(30)
          .objectFit(ImageFit.Contain)
      }
      .margin({ right: 12 })
      Text(label).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#333333')
      Blank()
      Text('→').fontSize(18).fontColor('#CCCCCC')
    }
    .width('100%').height(70).padding({ left: 15, right: 15 }).backgroundColor(bgColor).borderRadius(18).onClick(action)
  }

  build() {
    Column() {
      Tabs({ barPosition: BarPosition.End, controller: this.controller }) {
        // --- Tab 0: 主页 ---
        TabContent() {
          Stack({ alignContent: Alignment.Top }) {
            WeatherBackground()

            if (this.isLoggedIn) {
              PixelCat({ onClickCat: () => { this.controller.changeIndex(1); } })
            }

            InfoFloatingPanel()
            PetFloatCard()
            WeatherFloatCard()
          }
        }.tabBar(this.TabBuilder('主页', 0, $r('app.media.ic_tab_home')))

        // --- Tab 1: 详情/控制中心 ---
        TabContent() {
          Scroll() {
            Column() {
              Text("").fontSize(24).fontWeight(FontWeight.Bold).width('100%').margin({ top: 30, bottom: 20, left: 20 })

              // 顶部渐变状态卡片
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
              .width('92%').padding(25).borderRadius(24).linearGradient({ angle: 135, colors: this.temp >= 39.1 ? [['#FF4D4F', 0.0], ['#ff030201', 1.0]] : [['#4A90E2', 0.0], ['#34C759', 1.0]] })
              .shadow({ radius: 15, color: this.temp >= 39.1 ? 'rgba(255, 77, 79, 0.4)' : '#304A90E2', offsetY: 10 }).margin({ bottom: 5 })

              // --- 智能家居与宠物体温卡片 (完美对称版) ---
              Row({ space: 15 }) {
                SmartHomeEntryCard()
                HealthCardComponent({ title: "宠物体温", unit: "℃", color: this.temp > 39.1 ? '#FF3B30' : '#4CD964', icon: $r('app.media.temp'), type: 'temp' })
              }.width('92%').margin({ bottom: 25 })

              // 服务中心菜单
              Column({ space: 12 }) {
                Text("服务中心")
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .alignSelf(ItemAlign.Start)
                  .margin({ left: 10, bottom: 5 })

                this.QuickButton("宠物地图", $r('app.media.search'), '#F0F9FF', '#007DFF', () => {
                  if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                  router.push({ url: "pages/MapPage" });
                })
                this.QuickButton("历史轨迹", $r('app.media.destination'), '#F0FFF4', '#34C759', () => {
                  if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                  router.push({ url: "pages/TrackPage" });
                })
                this.QuickButton("宠物围栏", $r('app.media.zoning'), '#FFF7ED', '#F97316', () => {
                  if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                  router.push({ url: "pages/Fence" });
                })
                this.QuickButton("宠物健康", $r('app.media.medical_report'), '#F5F3FF', '#8B5CF6', () => {
                  if (!this.currentDeviceId) { promptAction.showToast({ message: '暂无绑定设备，请先去绑定' }); return; }
                  router.pushUrl({
                    url: "pages/HealthPage",
                    params: { temp: this.temp, stepCount: this.stepCount }
                  });
                })

                Row() {
                  Image($r('app.media.refresh_data'))
                    .width(20).height(20).margin({ right: 5 }).opacity(0.6)
                  Text("强制同步数据链路")
                    .fontSize(14)
                    .fontColor('#999999')
                }
                .margin({ top: 10 })
                .onClick(() => {
                  if (!this.isLoggedIn) {
                    router.pushUrl({ url: "pages/LoginPage" });
                  } else {
                    this.startMqttService(true);
                  }
                })
              }
              .width('92%')
            }.width('100%').padding({ bottom: 10 })
          }.edgeEffect(EdgeEffect.Spring)
        }.tabBar(this.TabBuilder('详情', 1, $r('app.media.ic_tab_detail'))).backgroundColor('#F8F9FA')

        // --- Tab 2: AI 助理 ---
        TabContent() {
          PetAiChat()
        }.tabBar(this.TabBuilder('', 2, $r('app.media.ic_tab_assistant')))

        // --- Tab 3: 宠圈 ---
        TabContent() {
          MomentsTab({ isLoggedIn: this.isLoggedIn })
        }.tabBar(this.TabBuilder('宠圈', 3, $r('app.media.ic_tab_moments')))

        // --- Tab 4: 我的 ---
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
                .width(64)
                .height(64)
                .borderRadius(32)
                .border({ width: 2, color: '#F4F5F7' })
                .objectFit(ImageFit.Cover)
                .margin({ right: 16 });

              Column() {
                Text(this.userName).fontSize(20).fontWeight(FontWeight.Bold).fontColor('#1A1A1A');
                Text(this.userBio).fontSize(13).fontColor('#8E8E93').margin({ top: 4 }).maxLines(1);
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)

              Image($r('app.media.previous'))
                .width(24).height(24).rotate({ angle: 180 }).fillColor('#C7C7CC')
            }
            .width('92%')
            .padding(20)
            .backgroundColor(Color.White)
            .borderRadius(20)
            .shadow({ radius: 20, color: 'rgba(0,0,0,0.03)', offsetY: 8 })
            .margin({ bottom: 25 })
            .onClick(() => {
              if (!this.isLoggedIn) {
                router.pushUrl({ url: "pages/LoginPage" });
              } else {
                router.pushUrl({ url: "pages/UserPage" });
              }
            });

            if (this.isLoggedIn) {
              Column() {
                SettingItemComponent({
                  title: "设备管理",
                  value: this.currentDeviceId || '未选择',
                  showDivider: true,
                  onClickAction: () => { router.pushUrl({ url: "pages/DeviceManagerPage" }); }
                })
                SettingItemComponent({
                  title: "偏好设置",
                  value: "",
                  showDivider: true,
                  onClickAction: () => { router.pushUrl({ url: "pages/SettingsPage2" }, router.RouterMode.Standard); }
                })
                SettingItemComponent({
                  title: "关于系统",
                  value: "",
                  showDivider: false,
                  onClickAction: () => { router.push({ url: "pages/SettingsPage"}); }
                })
              }
              .width('92%')
              .borderRadius(20)
              .clip(true)
              .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
              .margin({ bottom: 20 })

              Column() {
                SettingItemComponent({
                  title: "退出登录",
                  value: "",
                  showDivider: false,
                  isDestructive: true,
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
              .width('92%')
              .borderRadius(20)
              .clip(true)
              .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })

            } else {

              Column() {
                SettingItemComponent({
                  title: "立即登录 / 注册",
                  value: "享完整体验",
                  showDivider: true,
                  onClickAction: () => { router.pushUrl({ url: "pages/LoginPage" }); }
                })
                SettingItemComponent({
                  title: "关于系统",
                  value: "",
                  showDivider: false,
                  onClickAction: () => { router.push({ url: "pages/SettingsPage"}); }
                })
              }
              .width('92%')
              .borderRadius(20)
              .clip(true)
              .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
            }

          }
          .width('100%')
          .height('100%')
          .backgroundColor('#F2F2F7')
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

// ====================== 独立的卡片组件 ======================

// 🚀 完全对齐版的智能家居入口卡片
@Component
struct SmartHomeEntryCard {
  build() {
    Column() {
      // 顶部：小标题 + 靠右图标
      Row() {
        Text("智能家居").fontSize(14).fontColor('#6B8E73') // 柔和的森系灰绿色
        Blank() // 自动撑开，把图标推到最右侧
        Image($r('app.media.ic_tab_home'))
          .width(28).height(28)
          .fillColor('#439B47')
          .opacity(0.8)
      }.width('100%')

      // 底部：主数值 + 副文本
      Row() {
        Text("全屋智控").fontSize(22).fontWeight(FontWeight.Bold).fontColor('#2E5C31')
        Text("进入").fontSize(13).fontColor('#439B47').margin({ left: 4, top: 6 })
      }.width('100%')
    }
    .layoutWeight(1)
    .height(95) // ⚠️ 核心修复：锁死高度，与隔壁卡片100%绝对一致
    .padding(15)
    .justifyContent(FlexAlign.SpaceBetween) // ⚠️ 核心修复：上下元素完美两端分布
    .linearGradient({ angle: 135, colors: [['#F4FCF6', 0.0], ['#E5F5E9', 1.0]] }) // ⚠️ 微绿色通透渐变[cite: 3]
    .borderRadius(20)
    .shadow({ radius: 10, color: 'rgba(67, 155, 71, 0.15)', offsetY: 4 }) // 专属绿色弥散阴影
    .onClick(() => {
      router.pushUrl({ url: "pages/SmartHomePage" });
    })
  }
}

// 🚀 完全对齐版的宠物体温卡片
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
      // 顶部：小标题 + 靠右图标
      Row() {
        Text(this.title).fontSize(14).fontColor('#666666')
        Blank() // 自动撑开，把图标推到最右侧，与左边卡片实现镜像对齐！
        Image(this.icon)
          .width(28).height(28)
          .objectFit(ImageFit.Contain)
      }.width('100%')

      // 底部：主数值 + 单位
      Row() {
        Text(this.type === 'step' ? this.stepCount.toString() : this.temp.toFixed(1))
          .fontSize(26).fontWeight(FontWeight.Bold).fontColor(this.color)
        Text(this.unit).fontSize(14).fontColor('#999999').margin({ left: 4, top: 8 })
      }.width('100%')
    }
    .layoutWeight(1)
    .height(95) // ⚠️ 核心修复：锁死高度
    .padding(15)
    .justifyContent(FlexAlign.SpaceBetween) // ⚠️ 核心修复：上下元素完美两端分布
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .shadow({ radius: 10, color: '#08000000', offsetY: 4 })
  }
}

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
        Text(this.title)
          .fontSize(16)
          .fontWeight(this.isDestructive ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.isDestructive ? '#FF3B30' : '#2B2B2B')

        Blank()

        if (this.value) {
          Text(this.value)
            .fontSize(14)
            .fontColor('#8E8E93')
            .margin({ right: 8 })
        }

        if (!this.isDestructive) {
          Image($r('app.media.unprevious'))
            .width(20)
            .height(20)
            .rotate({ angle: 180 })
            .fillColor('#D1D1D6')
        }
      }
      .width('100%')
      .height(56)
      .padding({ left: 20, right: 20 })
      .backgroundColor(Color.White)
      .onClick(() => {
        if (this.onClickAction) {
          this.onClickAction();
        }
      })

      if (this.showDivider) {
        Divider().color('#F2F2F7').strokeWidth(1).margin({ left: 20, right: 20 })
      }
    }
  }
}