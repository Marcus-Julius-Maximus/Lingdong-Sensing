import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';

interface DeviceItemData {
  device_id: string;
  name: string;
  type: string;
  state: string;
}

interface DeviceListResponse {
  code: number;
  msg: string;
  data?: DeviceItemData[];
}

interface BaseResponse {
  code: number;
  msg: string;
}

class SmartDeviceUI {
  device_id: string = '';
  name: string = '';
  type: string = 'light';
  isOn: boolean = false;
  isSyncing: boolean = false;
}

// ==========================================
// 【组件】添加设备弹窗
// ==========================================
@CustomDialog
struct AddDeviceDialog {
  controller?: CustomDialogController;
  @State newName: string = '';
  @State newId: string = '';
  @State newType: string = 'light';

  confirmAction: (name: string, id: string, type: string) => void = () => {};

  build() {
    Column({ space: 16 }) {
      Text("添加新智能设备")
        .fontSize(20).fontWeight(600).fontColor('#2E5C31').margin({ bottom: 10, top: 10 })

      TextInput({ placeholder: "输入设备名称 (如: 桌面台灯)" })
        .height(48).backgroundColor('#F7F9F8').borderRadius(12)
        .onChange((val) => this.newName = val)

      TextInput({ placeholder: "输入 MQTT ID (如: light / fan)" })
        .height(48).backgroundColor('#F7F9F8').borderRadius(12)
        .onChange((val) => this.newId = val)

      Row() {
        Text("设备图标类型").fontSize(15).fontColor('#7F8C8D')
        Blank()
        Select([{ value: '灯具 (light)' }, { value: '风扇 (fan)' }, { value: '空调 (ac)' }])
          .selected(0)
          .value('灯具 (light)')
          .font({ size: 15 }).fontColor('#439B47')
          .backgroundColor('#F7F9F8').borderRadius(8)
          .onSelect((index: number) => {
            if (index === 0) this.newType = 'light';
            else if (index === 1) this.newType = 'fan';
            else if (index === 2) this.newType = 'ac';
          })
      }.width('100%').padding({ left: 4, right: 4, top: 8 })

      Row({ space: 15 }) {
        Button("取消")
          .backgroundColor('#F0F0F0').fontColor('#666666').layoutWeight(1).height(44)
          .onClick(() => this.controller?.close())
        Button("确认添加")
          .linearGradient({ angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] })
          .fontColor(Color.White).layoutWeight(1).height(44)
          .onClick(() => {
            if (!this.newName || !this.newId) {
              promptAction.showToast({ message: "请填写完整信息" });
              return;
            }
            this.confirmAction(this.newName, this.newId, this.newType);
            this.controller?.close();
          })
      }.width('100%').margin({ top: 20 })

    }
    .padding(24).backgroundColor(Color.White).borderRadius(24)
  }
}

// ==========================================
// 【主页面】智能家居中控
// ==========================================
@Entry
@Component
struct SmartHomePage {
  @State devices: SmartDeviceUI[] = [];
  @State isPageLoading: boolean = true;
  @State greeting: string = "你好";
  @StorageProp('userName') userName: string = '铲屎官';

  @State greenPosX: string = '-30%';
  @State greenPosY: string = '-15%';
  @State bluePosX: string = '20%';
  @State bluePosY: string = '60%';
  @State orbPosX: string = '80%';
  @State orbPosY: string = '10%';

  // 🌟 修复：轮询定时器必须放在主页面的状态里
  private pollingTimer: number = -1;

  private serverUrl: string = '';

  dialogController: CustomDialogController = new CustomDialogController({
    builder: AddDeviceDialog({
      confirmAction: (name: string, id: string, type: string): void => {
        this.addDeviceToServer(name, id, type);
      }
    }),
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  aboutToAppear() {
    this.updateGreeting();
    this.startAuroraAnimation();
    this.fetchDeviceList();

    // 🌟 新增：静默轮询，每 3 秒悄悄向服务器拉取一次最新状态
    this.pollingTimer = setInterval(() => {
      this.silentFetchDeviceList();
    }, 3000);
  }

  // 🌟 新增：页面销毁时务必清除定时器，防止内存泄漏和后台无效请求
  aboutToDisappear() {
    clearInterval(this.pollingTimer);
  }

  updateGreeting() {
    const hour = new Date().getHours();
    if (hour >= 5 && hour < 12) this.greeting = "早上好";
    else if (hour >= 12 && hour < 18) this.greeting = "下午好";
    else this.greeting = "晚上好";
  }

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
      this.orbPosX = '60%';
      this.orbPosY = '20%';
    });
  }

  getDeviceIcon(type: string): Resource {
    switch (type) {
      case 'light': return $r('app.media.device_light');
      case 'fan': return $r('app.media.device_fan');
      case 'ac': return $r('app.media.device_ac');
      default: return $r('app.media.device_light');
    }
  }

  async fetchDeviceList() {
    this.isPageLoading = true;
    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "action": "list" },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as DeviceListResponse;
      if (resData.code === 200 && resData.data) {
        let uiList: SmartDeviceUI[] = [];
        for (let item of resData.data) {
          let dev = new SmartDeviceUI();
          dev.device_id = item.device_id;
          dev.name = item.name;
          dev.type = item.type;
          dev.isOn = (item.state === 'ON');
          dev.isSyncing = false;
          uiList.push(dev);
        }

        animateTo({ duration: 400, curve: Curve.EaseOut }, () => {
          this.devices = uiList;
        });
      }
    } catch (e) {
      promptAction.showToast({ message: '网络异常，获取列表失败' });
    } finally {
      this.isPageLoading = false;
      httpRequest.destroy();
    }
  }

  // 🌟 新增：静默对比刷新逻辑 (只更新状态变了的设备，不闪屏，防打断)
  // 🌟 修复：使用传统 for 循环替代 .find()，完美绕过 ArkTS 类型推导报错
  async silentFetchDeviceList() {
    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "action": "list" },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as DeviceListResponse;
      if (resData.code === 200 && resData.data) {
        let remoteList = resData.data as DeviceItemData[]; // 强转列表类型

        for (let i = 0; i < this.devices.length; i++) {
          let localDev = this.devices[i];

          // 1. 显式声明变量，默认设为 null
          let remoteDev: DeviceItemData | null = null;

          // 2. 用基础 for 循环去匹配设备，ArkTS 绝对不会报错
          for (let j = 0; j < remoteList.length; j++) {
            if (remoteList[j].device_id === localDev.device_id) {
              remoteDev = remoteList[j];
              break;
            }
          }

          // 3. 对比状态并静默刷新 UI
          if (remoteDev !== null && !localDev.isSyncing && (remoteDev.state === 'ON') !== localDev.isOn) {
            animateTo({ duration: 300, curve: Curve.FastOutSlowIn }, () => {
              this.devices[i].isOn = (remoteDev!.state === 'ON');
              this.devices.splice(i, 1, this.devices[i]); // 强制触发 UI 刷新
            });
          }
        }
      }
    } catch (e) {
      // 静默轮询出错不弹窗，当没发生过
    } finally {
      httpRequest.destroy();
    }
  }

  async addDeviceToServer(name: string, id: string, type: string) {
    this.isPageLoading = true;
    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "action": "add", "device_id": id, "name": name, "type": type },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as BaseResponse;
      if (resData.code === 200) {
        promptAction.showToast({ message: '设备添加成功' });
        this.fetchDeviceList();
      } else {
        promptAction.showToast({ message: resData.msg });
        this.isPageLoading = false;
      }
    } catch (e) {
      promptAction.showToast({ message: '添加失败，请检查网络' });
      this.isPageLoading = false;
    } finally {
      httpRequest.destroy();
    }
  }

  async deleteDeviceFromServer(index: number) {
    let targetDevice = this.devices[index];

    promptAction.showDialog({
      title: '移除设备',
      message: `确定要移除 "${targetDevice.name}" 吗？\n移除后与其绑定的自动化场景也将被清理。`,
      buttons: [
        { text: '取消', color: '#666666' },
        { text: '移除', color: '#FF3B30' }
      ]
    }).then(async (data) => {
      if (data.index === 1) {
        this.isPageLoading = true;
        let httpRequest = http.createHttp();
        try {
          let response = await httpRequest.request(this.serverUrl, {
            method: http.RequestMethod.POST,
            header: { 'Content-Type': 'application/json' },
            extraData: { "action": "delete", "device_id": targetDevice.device_id },
            expectDataType: http.HttpDataType.OBJECT
          });

          let resData = response.result as BaseResponse;
          if (resData.code === 200) {
            promptAction.showToast({ message: '设备已移除' });
            animateTo({ duration: 300, curve: Curve.EaseOut }, () => {
              this.devices.splice(index, 1);
            });
          } else {
            promptAction.showToast({ message: resData.msg });
          }
        } catch (e) {
          promptAction.showToast({ message: '移除失败，请检查网络' });
        } finally {
          this.isPageLoading = false;
          httpRequest.destroy();
        }
      }
    });
  }

  async toggleDevice(index: number, targetState: boolean) {
    let targetDevice = this.devices[index];
    if (targetDevice.isSyncing) return;

    let commandToSend = targetState ? "ON" : "OFF";

    targetDevice.isOn = targetState;
    targetDevice.isSyncing = true;
    this.devices.splice(index, 1, targetDevice);

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "action": "set", "device_id": targetDevice.device_id, "state": commandToSend },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as BaseResponse;
      if (resData.code === 200) {
        promptAction.showToast({ message: '控制成功' });
      } else {
        promptAction.showToast({ message: '控制失败: ' + resData.msg });
        targetDevice.isOn = !targetState;
      }
    } catch (e) {
      promptAction.showToast({ message: '指令发送失败，网络异常' });
      targetDevice.isOn = !targetState;
    } finally {
      targetDevice.isSyncing = false;
      this.devices.splice(index, 1, targetDevice);
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {

      // ==========================================
      // 1. 极光流体背景层
      // ==========================================
      Column().width('100%').height('100%').backgroundColor('#F7F9F8')

      Column()
        .width('120%').aspectRatio(1)
        .position({ x: this.greenPosX, y: this.greenPosY })
        .radialGradient({ center: ['50%', '50%'], radius: '50%', colors: [['rgba(168, 224, 99, 0.45)', 0.0], ['rgba(168, 224, 99, 0.0)', 1.0]] })

      Column()
        .width('110%').aspectRatio(1)
        .position({ x: this.bluePosX, y: this.bluePosY })
        .radialGradient({ center: ['50%', '50%'], radius: '50%', colors: [['rgba(86, 204, 242, 0.4)', 0.0], ['rgba(86, 204, 242, 0.0)', 1.0]] })

      Circle()
        .width(100).height(100).fill('#FFD166').opacity(0.15).blur(30)
        .position({ x: this.orbPosX, y: this.orbPosY })

      // ==========================================
      // 2. 页面主体结构
      // ==========================================
      Column() {
        // --- 顶部导航栏 ---
        Row() {
          Image($r('app.media.previous'))
            .width(24).height(24).fillColor('#2E5C31')
            .objectFit(ImageFit.Contain).onClick(() => router.back())

          Blank()

          if (this.isPageLoading) {
            LoadingProgress().width(24).height(24).color('#439B47')
          } else {
            Text('+')
              .fontSize(36).fontWeight(FontWeight.Lighter).fontColor('#2E5C31')
              .onClick(() => { this.dialogController.open(); })
          }
        }
        .width('100%')
        .padding({ top: 45, bottom: 10, left: 20, right: 20 })
        .zIndex(10)

        // --- 装饰：智能问候与状态微件 ---
        Column() {
          Text(`${this.greeting}，${this.userName}`)
            .fontSize(28).fontWeight(700).fontColor('#2E5C31')
            .margin({ bottom: 12 })

          Row() {
            // 左侧：设备数量状态指示器
            Row() {
              Circle().width(8).height(8).fill('#439B47').margin({ right: 6 })
              Text(this.devices.length > 0 ? `已开启 ${this.devices.filter(d => d.isOn).length} 个设备` : '暂无设备运行')
                .fontSize(13).fontColor('#7A8B7C')
            }.padding({ top: 6, bottom: 6, left: 10, right: 12 }).backgroundColor('rgba(255,255,255,0.6)').borderRadius(12)

            Blank()

            // 右侧：新增“自动化/智能场景”入口按钮
            Row() {
              Text('✨ 智能场景')
                .fontSize(13).fontWeight(600).fontColor('#439B47')
            }
            .padding({ top: 6, bottom: 6, left: 14, right: 14 })
            .backgroundColor('rgba(67, 155, 71, 0.12)')
            .borderRadius(12)
            .onClick(() => {
              router.pushUrl({ url: "pages/AutomationPage" });
            })

          }.width('100%').alignItems(VerticalAlign.Center)
        }
        .width('100%').alignItems(HorizontalAlign.Start)
        .padding({ left: 24, right: 24, bottom: 20 })

        // --- 设备网格流 ---
        if (this.devices.length === 0 && !this.isPageLoading) {
          Column() {
            Image($r('app.media.settings')).width(80).height(80).fillColor('#D1D1D6').margin({ bottom: 20 })
            Text("设备列表为空").fontSize(18).fontColor('#A0AAB2').margin({ bottom: 10 })
            Text("点击右上角 + 号接入智能家居").fontSize(14).fontColor('#C7C7CC')
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)

        } else {
          Scroll() {
            Grid() {
              ForEach(this.devices, (item: SmartDeviceUI, index: number) => {
                GridItem() {
                  Column() {
                    Row() {
                      Image(this.getDeviceIcon(item.type))
                        .width(32).height(32).objectFit(ImageFit.Contain)
                        .fillColor(item.isOn ? '#FFFFFF' : '#60B664')

                      Blank()

                      if (item.isSyncing) {
                        LoadingProgress().width(24).height(24).color(item.isOn ? '#FFFFFF' : '#439B47')
                      } else {
                        Toggle({ type: ToggleType.Switch, isOn: item.isOn })
                          .selectedColor('#439B47')
                          .switchPointColor('#FFFFFF')
                          .onChange((isOn: boolean) => {
                            this.toggleDevice(index, isOn);
                          })
                      }
                    }.width('100%').alignItems(VerticalAlign.Top)

                    Blank()

                    Row() {
                      Column() {
                        Text(item.name)
                          .fontSize(16).fontWeight(600)
                          .fontColor(item.isOn ? '#FFFFFF' : '#202124').margin({ bottom: 4 })
                        Text(item.isOn ? '已启动' : '休眠中')
                          .fontSize(12).fontColor(item.isOn ? 'rgba(255,255,255,0.85)' : '#A0AAB2')
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

                      Text('⋮')
                        .fontSize(22).fontWeight(FontWeight.Bold)
                        .fontColor(item.isOn ? 'rgba(255,255,255,0.9)' : '#A0AAB2')
                        .padding({ left: 10, right: 4, top: 4, bottom: 4 })
                        .bindMenu([
                          {
                            value: '设备详情',
                            action: () => { promptAction.showToast({ message: '此设备运行良好' }); }
                          },
                          {
                            value: '移除设备',
                            action: () => { this.deleteDeviceFromServer(index); }
                          }
                        ])
                    }.width('100%').alignItems(VerticalAlign.Bottom)
                  }
                  .width('100%').height(140).padding(16).borderRadius(24)
                  .backgroundColor(item.isOn ? 'transparent' : 'rgba(255, 255, 255, 0.65)')
                  .linearGradient(item.isOn ? { angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] } : null)
                  .backgroundBlurStyle(item.isOn ? BlurStyle.NONE : BlurStyle.Thin)
                  .border({ width: item.isOn ? 0 : 1.5, color: 'rgba(255, 255, 255, 0.9)' })
                  .shadow({ radius: 15, color: item.isOn ? 'rgba(67, 155, 71, 0.35)' : 'rgba(0,0,0,0.03)', offsetY: 6 })
                  .animation({ duration: 300, curve: Curve.FastOutSlowIn })
                }
              })
            }
            .columnsTemplate('1fr 1fr')
            .columnsGap(16).rowsGap(16)
            .padding({ left: 20, right: 20, top: 10, bottom: 40 })
          }
          .layoutWeight(1)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%').height('100%')
    }
    .width('100%').height('100%')
  }
}