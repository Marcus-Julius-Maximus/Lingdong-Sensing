import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { globalManager } from './utils/GlobalContext';

interface DeviceItem {
  device_id: string;
  pet_name: string; // 必定从云端返回
  bind_time: string;
}

interface DeviceListResponse {
  code: number;
  msg: string;
  data?: DeviceItem[] | null;
}

interface CommonResponse {
  code: number;
  msg: string;
}

@Entry
@Component
struct DeviceManagerPage {
  @State deviceList: DeviceItem[] = [];
  @State isLoading: boolean = true;

  @State newDeviceId: string = '';
  @State newProductKey: string = '';
  @State newPetName: string = '';
  @State isBinding: boolean = false;

  @StorageLink('currentDeviceId') currentDeviceId: string = '';

  private serverUrl: string = '';

  aboutToAppear() {
    this.fetchDeviceList();
  }

  async fetchDeviceList() {
    this.isLoading = true;
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;

    if (!token) return;

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(
        this.serverUrl + 'get_devices.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: { "token": token },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as DeviceListResponse;
      if (resData.code === 200 && resData.data) {
        // 直接使用云端返回的数据，云端已经包含了 pet_name
        let rawList = resData.data;

        let deletedStr = await pref.get('deleted_devices', '[]') as string;
        let deletedArray: string[] = JSON.parse(deletedStr);
        this.deviceList = rawList.filter(device => !deletedArray.includes(device.device_id));

        if (this.deviceList.length > 0 && !this.currentDeviceId) {
          this.switchDevice(this.deviceList[0].device_id);
        }
      }
    } catch (e) {
      promptAction.showToast({ message: '获取设备列表失败' });
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  async bindNewDevice() {
    if (!this.newDeviceId || !this.newProductKey) {
      promptAction.showToast({ message: '设备ID和安全密钥不能为空' });
      return;
    }

    this.isBinding = true;
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(
        this.serverUrl + 'bind_device.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: {
            "token": token,
            "device_id": this.newDeviceId,
            "product_key": this.newProductKey,
            "pet_name": this.newPetName || '我的宠物' // 👇 核心：把名字传给服务器保存
          },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as CommonResponse;
      if (resData.code === 200) {
        promptAction.showToast({ message: '设备绑定成功' });

        this.newDeviceId = '';
        this.newProductKey = '';
        this.newPetName = '';
        this.fetchDeviceList();
      } else {
        promptAction.showToast({ message: resData.msg });
      }
    } catch (e) {
      promptAction.showToast({ message: '网络错误，绑定失败' });
    } finally {
      this.isBinding = false;
      httpRequest.destroy();
    }
  }

  async confirmDeleteDevice(item: DeviceItem) {
    promptAction.showDialog({
      title: '解除绑定',
      message: `确定要移除设备「${item.pet_name}」吗？\n此操作将解除该账号与硬件的绑定关系。`,
      buttons: [
        { text: '取消', color: '#007AFF' },
        { text: '解绑', color: '#FF3B30' }
      ]
    }).then(async (data) => {
      if (data.index === 1) {
        promptAction.showToast({ message: '正在向云端发起解绑...' });

        let pref = await preferences.getPreferences(getContext(this), 'user_store');
        let token = await pref.get('token', '') as string;
        let httpRequest = http.createHttp();

        try {
          let response = await httpRequest.request(
            this.serverUrl + 'unbind_device.php',
            {
              method: http.RequestMethod.POST,
              header: { 'Content-Type': 'application/json' },
              extraData: { "token": token, "device_id": item.device_id },
              expectDataType: http.HttpDataType.OBJECT
            }
          );
          let resData = response.result as CommonResponse;

          if (resData.code === 200) {
            promptAction.showToast({ message: '设备已彻底解绑' });

            this.deviceList = this.deviceList.filter(d => d.device_id !== item.device_id);

            if (this.currentDeviceId === item.device_id) {
              if (this.deviceList.length > 0) {
                this.switchDevice(this.deviceList[0].device_id);
              } else {
                this.currentDeviceId = '';
                AppStorage.setOrCreate('currentDeviceId', '');
                await pref.put('currentDeviceId', '');
                globalManager.disconnect();
                AppStorage.setOrCreate('battery', 0);
                AppStorage.setOrCreate('temp', 0);
                AppStorage.setOrCreate('humidity', 0);
                AppStorage.setOrCreate('stepCount', 0);
                AppStorage.setOrCreate('lastSyncTime', 0);
                AppStorage.setOrCreate('petPos', [0, 0]);

              }
            }
            await pref.flush();

          } else {
            promptAction.showToast({ message: '解绑失败: ' + resData.msg });
          }
        } catch (e) {
          promptAction.showToast({ message: '网络请求失败，无法解绑' });
        } finally {
          httpRequest.destroy();
        }
      }
    });
  }

  @Builder DeleteButton(item: DeviceItem) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 4 }) {
        Image($r('app.media.delete')).width(22).height(22).fillColor('#FFFFFF')
        Text('解绑').fontSize(13).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
      }.justifyContent(FlexAlign.Center)
    }
    .width(80).height('100%').backgroundColor('#FF3B30')
    .onClick(() => { this.confirmDeleteDevice(item); })
  }

  async switchDevice(deviceId: string) {
    this.currentDeviceId = deviceId;
    AppStorage.setOrCreate('currentDeviceId', deviceId);
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    await pref.put('currentDeviceId', deviceId);
    let token = await pref.get('token', '') as string; // 拿到 token
    await pref.flush();

    promptAction.showToast({ message: `已切换至设备: ${deviceId}` });
    let payload = JSON.stringify({ action: "get_latest", device_id: deviceId });
    globalManager.publish("app/sync/request", payload);

    // 👇 新增核心：静默向云端同步“该设备为激活状态”
    if (token) {
      let httpRequest = http.createHttp();
      httpRequest.request(
        this.serverUrl + 'set_active_device.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: { "token": token, "device_id": deviceId }
        }
      ).catch(() => {
        console.warn('云端状态同步失败，但不影响本地使用');
      }).finally(() => {
        httpRequest.destroy();
      });
    }

    setTimeout(() => { router.back(); }, 500);
  }

  build() {
    Column() {
      Row() {
        Button({ type: ButtonType.Circle }) { Image($r('app.media.previous')).width(20).height(20) }
        .width(40).height(40).backgroundColor('#FFFFFF').shadow({ radius: 10, color: '#10000000', offsetY: 4 })
        .onClick(() => router.back())
        Text('设备管理').fontSize(20).fontWeight(FontWeight.Bold).fontColor('#1A1A1A').margin({ left: 16 })
        Blank()
      }.width('100%').padding({ left: 24, right: 24, top: 50, bottom: 20 })

      Scroll() {
        Column() {
          Text('连接新硬件').fontSize(13).fontColor('#8E8E93').width('100%').padding({ left: 32, bottom: 8 })

          Column() {
            TextInput({ text: this.newDeviceId, placeholder: '设备SN/序列号' })
              .height(55).backgroundColor(Color.Transparent).placeholderColor('#C7C7CC').fontSize(16)
              .onChange(v => this.newDeviceId = v)

            Divider().color('#F2F2F7').strokeWidth(1).margin({ left: 16, right: 16 })

            TextInput({ text: this.newProductKey, placeholder: '设备密钥/PIN码' })
              .height(55).backgroundColor(Color.Transparent).placeholderColor('#C7C7CC').fontSize(16)
              .type(InputType.Password)
              .onChange(v => this.newProductKey = v)

            Divider().color('#F2F2F7').strokeWidth(1).margin({ left: 16, right: 16 })

            // 提示文案也改回云端相关了
            TextInput({ text: this.newPetName, placeholder: '设定宠物昵称' })
              .height(55).backgroundColor(Color.Transparent).placeholderColor('#C7C7CC').fontSize(16)
              .onChange(v => this.newPetName = v)
          }
          .width('92%').backgroundColor(Color.White).borderRadius(16)
          .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })

          Button(this.isBinding ? '验证中...' : '校验并绑定')
            .width('64%').height(50).backgroundColor('#ffd6eed8').margin({ top: 16, bottom: 35 }).borderRadius(12)
            .fontColor('#34C759').fontWeight(FontWeight.Medium)
            .onClick(() => { if (!this.isBinding) this.bindNewDevice(); })

          Text('已绑定的硬件').fontSize(13).fontColor('#8E8E93').width('100%').padding({ left: 32, bottom: 8 })

          if (this.isLoading) {
            Text('加载中...').margin({ top: 20 }).fontColor('#8E8E93').fontSize(14)
          } else if (this.deviceList.length === 0) {
            Text('暂无绑定设备').margin({ top: 20 }).fontColor('#8E8E93').fontSize(14)
          } else {
            List() {
              ForEach(this.deviceList, (item: DeviceItem) => {
                ListItem() {
                  Row() {
                    Column() {
                      Text(item.pet_name).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
                      Text(`SN: ${item.device_id}`).fontSize(13).fontColor('#8E8E93').margin({ top: 4 })
                    }.alignItems(HorizontalAlign.Start)
                    Blank()
                    if (this.currentDeviceId === item.device_id) {
                      Text('使用中').fontSize(12).fontWeight(FontWeight.Medium).fontColor('#34C759')
                        .backgroundColor('#E8F5E9').padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(8)
                    } else {
                      Image($r('app.media.previous')).width(20).height(20).rotate({ angle: 180 }).fillColor('#D1D1D6')
                    }
                  }
                  .width('100%').padding({ left: 20, right: 20, top: 16, bottom: 16 }).backgroundColor(Color.White)
                }
                .swipeAction({ end: this.DeleteButton(item), edgeEffect: SwipeEdgeEffect.None })
                .onClick(() => this.switchDevice(item.device_id))
              })
            }
            .width('92%').backgroundColor(Color.White).borderRadius(16).clip(true)
            .divider({ strokeWidth: 1, color: '#F2F2F7', startMargin: 20, endMargin: 20 })
            .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
          }
        }
        .width('100%').padding({ bottom: 40 })
      }.scrollBar(BarState.Off).width('100%').layoutWeight(1)
    }
    .width('100%').height('100%').backgroundColor('#F2F2F7')
  }
}