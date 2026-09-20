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

// 👇 修复点 1：拆分内嵌对象，单独定义一个合法的硬件子项接口，消除字面量声明报错
interface SimpleDeviceItem {
  device_id: string;
  is_active?: number | string;
}

interface SimpleDeviceListResponse {
  code: number;
  data?: Array<SimpleDeviceItem>; // 👈 这样写完全符合 ArkTS 的类型检查规范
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

  async checkLoginStatus() {
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;

    if (!token) {
      console.info("[Index] 游客模式启动，停止一切服务器请求");
      this.isLoggedIn = false;
      this.findTip = "游客模式，数据暂不更新";
      // 游客的默认展示信息
      AppStorage.setOrCreate('userName', '未登录');
      AppStorage.setOrCreate('userBio', '点击此处登录或注册');
      AppStorage.setOrCreate('userIcon', '');
      return false;
    } else {
      console.info("[Index] 用户已登录, Token: " + token);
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
      console.warn('MQTT_TAG: 发现设备活动中断');
      this.isAutoStarted = false;
      this.startMqttService(true);
    }, 90000);
  }

  async startMqttService(force: boolean = false) {
    if (!this.isLoggedIn) {
      console.info('MQTT_TAG: [拦截] 游客模式下禁止连接服务器');
      return;
    }

    if (!force && this.isAutoStarted) {
      console.info('MQTT_TAG: [拦截] 自动连接已在进行中，跳过重复请求');
      return;
    }

    console.info(`MQTT_TAG: [主页动作] ${force ? '强制' : '自动'}启动同步服务...`);
    try {
      this.findTip = force ? "正在强制刷新链路..." : "正在建立初始连接...";
      if (!force) this.isAutoStarted = true;

      await globalManager.connectToServer(force);
    } catch (e) {
      this.findTip = "网络连接失败";
      if (!force) this.isAutoStarted = false;
    }
  }

  aboutToAppear() {
    webview.WebviewController.initializeWebEngine();
    globalManager.init(getContext(this) as common.UIAbilityContext);

    (async () => {
      console.info('MQTT_TAG: 页面加载中...');

      let loggedIn = await this.checkLoginStatus();

      if (loggedIn) {
        let pref = await preferences.getPreferences(getContext(this), 'user_store');
        let token = await pref.get('token', '') as string;
        let savedDeviceId = await pref.get('currentDeviceId', '') as string;

        // 终极修复：如果发现当前没有选中设备（比如刚登录），主动去服务器拉取第一台设备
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

            // 👇 修复点 2：将强转类型换成刚才定义好的标准合法接口
            let resData = response.result as SimpleDeviceListResponse;
            if (resData.code === 200 && resData.data && resData.data.length > 0) {
              let activeDevice = resData.data.find(d => Number(d.is_active) === 1);

              if (activeDevice) {
                // 如果云端有记忆，直接加载记忆的设备！
                savedDeviceId = activeDevice.device_id;
              } else {
                // 如果云端没有记忆（比如第一次绑定），默认选第一台
                savedDeviceId = resData.data[0].device_id;
              }
              await pref.put('currentDeviceId', savedDeviceId);
              await pref.flush();
            }
          } catch (e) {
            console.error('MQTT_TAG: 尝试静默拉取设备列表失败');
          } finally {
            httpRequest.destroy();
          }
        }

        // 把最终确定的设备号写入内存
        if (savedDeviceId) {
          AppStorage.setOrCreate('currentDeviceId', savedDeviceId);
        }

        // 拉取个人资料...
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
          console.error("同步个人资料失败", e);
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
      console.info('MQTT_TAG: 页面异步初始化完成');
    })();
  }

  onPageShow() {
    try {
      this.controller.preloadItems([2]).catch(() => {});
    } catch (e) { }
    try {
      this.controller.preloadItems([3]).catch(() => {});
    } catch (e) { }
    // 强制从本地物理存储拉取最新 ID，打破跨页面的 UI 缓存不刷新问题
    preferences.getPreferences(getContext(this), 'user_store').then((pref) => {
      pref.get('currentDeviceId', '').then((savedId) => {
        let id = savedId as string;
        if (id && this.currentDeviceId !== id) {
          this.currentDeviceId = id; // 只要赋值，立马触发 UI 重绘！
          AppStorage.setOrCreate('currentDeviceId', id); // 强力同步内存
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
        }.tabBar('主页')

        TabContent() {
          Scroll() {
            Column() {
              Text("").fontSize(24).fontWeight(FontWeight.Bold).width('100%').margin({ top: 30, bottom: 20, left: 20 })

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

              Row({ space: 15 }) {
                HealthCardComponent({ title: "今日步数", unit: "步", color: '#6200EE', type: 'step' })
                HealthCardComponent({ title: "宠物体温", unit: "℃", color: this.temp > 39.1 ? '#FF3B30' : '#4CD964', icon: $r('app.media.temp'), type: 'temp' })
              }.width('92%').margin({ bottom: 25 })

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
        }.tabBar('详情').backgroundColor('#F8F9FA')

        TabContent() {
          PetAiChat()
        }.tabBar('助理')

        TabContent() {
          MomentsTab({ isLoggedIn: this.isLoggedIn })
        }.tabBar('宠圈')

        TabContent() {
          Column() {
            Text('我的')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .width('100%')
              .padding({ left: '4%' })
              .margin({ top: 50, bottom: 20, left: 24 });

            // 1. 顶部个人信息卡片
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

              // 增加一个右侧小箭头，暗示可点击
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

            // 2. 现代卡片式菜单区域
            if (this.isLoggedIn) {

              // --- 已登录的常规菜单组 ---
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
              .clip(true) // 裁剪圆角
              .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
              .margin({ bottom: 20 })

              // --- 退出登录单独成组 (危险操作规范) ---
              Column() {
                SettingItemComponent({
                  title: "退出登录",
                  value: "",
                  showDivider: false,
                  isDestructive: true,
                  onClickAction: async () => {
                    // 1. 彻底清空本地持久化存储（连带删除宠物名、黑名单、历史Token）
                    let pref = await preferences.getPreferences(getContext(this), 'user_store');
                    await pref.clear();
                    await pref.flush();

                    // 2. 切断底层 MQTT 服务器长连接，拒绝继续接收旧设备的心跳
                    globalManager.disconnect();

                    // 3. 将全局内存（AppStorage）强行复位为白板状态
                    AppStorage.setOrCreate('currentDeviceId', '');
                    AppStorage.setOrCreate('battery', 0);
                    AppStorage.setOrCreate('temp', 0);
                    AppStorage.setOrCreate('humidity', 0);
                    AppStorage.setOrCreate('stepCount', 0);
                    AppStorage.setOrCreate('lastSyncTime', 0);
                    AppStorage.setOrCreate('userName', '游客');
                    AppStorage.setOrCreate('userBio', '登录以体验完整功能');
                    AppStorage.setOrCreate('userIcon', '');

                    // 4. 重置页面内状态
                    this.isLoggedIn = false;
                    this.connectStatus = false;
                    this.isAutoStarted = false;

                    // 5. 踢回登录页
                    router.replaceUrl({ url: "pages/LoginPage" });
                  }
                })
              }
              .width('92%')
              .borderRadius(20)
              .clip(true)
              .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })

            } else {

              // --- 未登录状态菜单组 ---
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
        }.tabBar('我的')
      }
      .barMode(BarMode.Fixed).onChange((index: number) => { this.currentIndex = index; }).width('100%').height('100%')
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
        Text(this.title).fontSize(14).fontColor('#666666')
        Image(this.icon)
          .width(30)
          .height(30)
          .objectFit(ImageFit.Contain).margin({ right: 5 })
      }.width('100%').margin({ bottom: 10 })

      Row() {
        Text(this.type === 'step' ? this.stepCount.toString() : this.temp.toFixed(1)).fontSize(26).fontWeight(FontWeight.Bold).fontColor(this.color)
        Text(this.unit).fontSize(14).fontColor('#999999').margin({ left: 4, top: 8 })
      }.width('100%')
    }.layoutWeight(1).padding(15).backgroundColor('#FFFFFF').borderRadius(20).shadow({ radius: 8, color: '#08000000', offsetY: 4 })
  }
}