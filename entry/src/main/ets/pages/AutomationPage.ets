import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';

interface AutoRule {
  id: number;
  name: string;
  trigger_type: string;
  operator: string;
  threshold: number;
  action_device_id: string;
  action_state: string;
  is_active: number;
}

interface DropdownItem {
  device_id: string;
  name: string;
}

export interface CreateRulePayload {
  name: string;
  trigger_type: string;
  operator: string;
  threshold: string;
  action_device_id: string;
  action_state: string;
}

@CustomDialog
struct CreateAutoDialog {
  controller?: CustomDialogController;
  @State newName: string = '';
  @State triggerType: string = 'ntc_temp';
  @State operator: string = '>';
  @State threshold: string = '';
  @State targetDeviceId: string = '';
  @State targetState: string = 'ON';

  @State availableDevices: DropdownItem[] = [];

  confirmAction: (data: CreateRulePayload) => void = () => {};

  aboutToAppear() {
    this.fetchDevices();
  }

  async fetchDevices() {
    let httpRequest = http.createHttp();
    try {
      let res = await httpRequest.request('', {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' }, // 💡 修复：补全请求头，否则 PHP 无法解析 action 导致下拉框消失
        extraData: { "action": "get_devices" },
        expectDataType: http.HttpDataType.OBJECT
      });
      let json = res.result as Record<string, Object>;
      if (json.code === 200) {
        this.availableDevices = json.data as DropdownItem[];
        // 自动选中列表里的第一个设备
        if (this.availableDevices.length > 0) {
          this.targetDeviceId = this.availableDevices[0].device_id;
        }
      }
    } catch (e) {
      console.error("加载设备列表失败", e);
    } finally {
      httpRequest.destroy();
    }
  }

  build() {
    Column({ space: 16 }) {
      Text("创建智能场景").fontSize(20).fontWeight(600).fontColor('#2E5C31').margin({ bottom: 10 })

      TextInput({ placeholder: "场景名称" })
        .backgroundColor('#F7F9F8').borderRadius(12)
        .onChange((v) => this.newName = v)

      Row({ space: 8 }) {
        Select([{value: '宠物 NTC 体温'}, {value: '环境温度'}, {value: '环境湿度'}])
          .value('宠物 NTC 体温').layoutWeight(2).backgroundColor('#F7F9F8').borderRadius(8)
          .onSelect((i) => { this.triggerType = ['ntc_temp', 'temp', 'humidity'][i]; })

        Select([{value: '高于 (>)'}, {value: '低于 (<)'}])
          .value('高于 (>)').layoutWeight(1).backgroundColor('#F7F9F8').borderRadius(8)
          .onSelect((i) => { this.operator = i === 0 ? '>' : '<'; })
      }.width('100%')

      TextInput({ placeholder: "输入阈值数值" })
        .type(InputType.NUMBER_DECIMAL) // 💡 修复：改为 NumberDecimal，解锁小数点输入
        .backgroundColor('#F7F9F8').borderRadius(12)
        .onChange((v) => this.threshold = v)

      Row({ space: 8 }) {
        Text("执行").fontSize(14).fontColor('#666')

        // 💡 修复：加入防空判断，如果有设备就渲染下拉框，没设备就提示
        if (this.availableDevices.length > 0) {
          Select(this.availableDevices.map((d): SelectOption => ({ value: d.name })))
            .value(this.availableDevices[0].name).layoutWeight(1).backgroundColor('#F7F9F8').borderRadius(8)
            .onSelect((i) => { this.targetDeviceId = this.availableDevices[i].device_id; })
        } else {
          Text("暂无设备，请先去添加").fontSize(13).fontColor('#FF3B30').layoutWeight(1)
        }

        Select([{value: '开启 (ON)'}, {value: '关闭 (OFF)'}])
          .value('开启 (ON)').backgroundColor('#F7F9F8').borderRadius(8)
          .onSelect((i) => { this.targetState = i === 0 ? 'ON' : 'OFF'; })
      }.width('100%').margin({ top: 5 })

      Row({ space: 15 }) {
        Button("取消").backgroundColor('#F0F0F0').fontColor('#666').layoutWeight(1).onClick(() => this.controller?.close())
        Button("确认").linearGradient({ angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] }).fontColor(Color.White).layoutWeight(1)
          .onClick(() => {
            // 校验是否完整
            if (!this.newName || !this.threshold || !this.targetDeviceId) {
              promptAction.showToast({ message: "请填写完整信息" }); return;
            }

            let payload: CreateRulePayload = {
              name: this.newName,
              trigger_type: this.triggerType,
              operator: this.operator,
              threshold: this.threshold,
              action_device_id: this.targetDeviceId,
              action_state: this.targetState
            };
            this.confirmAction(payload);
            this.controller?.close();
          })
      }.width('100%').margin({ top: 15 })
    }.padding(24).backgroundColor(Color.White).borderRadius(24)
  }
}

@Entry
@Component
struct AutomationPage {
  @State rules: AutoRule[] = [];
  @State isLoading: boolean = true;
  private serverUrl: string = '';

  dialogController: CustomDialogController = new CustomDialogController({
    builder: CreateAutoDialog({
      confirmAction: (data: CreateRulePayload): void => {
        this.createRule(data);
      }
    }),
    alignment: DialogAlignment.Center, customStyle: true
  });

  aboutToAppear() { this.fetchRules(); }

  async fetchRules() {
    this.isLoading = true;
    let req = http.createHttp();
    try {
      let res = await req.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "action": "list" },
        expectDataType: http.HttpDataType.OBJECT
      });
      let json = res.result as Record<string, Object>;
      if (json.code === 200) this.rules = json.data as AutoRule[];
    } catch (e) {
      console.error("加载自动化列表失败", e);
    } finally {
      this.isLoading = false;
      req.destroy();
    }
  }

  async createRule(payload: CreateRulePayload) {
    let req = http.createHttp();
    let finalPayload: Record<string, string | number> = {
      "action": "add",
      "name": payload.name,
      "trigger_type": payload.trigger_type,
      "operator": payload.operator,
      "threshold": payload.threshold,
      "action_device_id": payload.action_device_id,
      "action_state": payload.action_state
    };
    await req.request(this.serverUrl, {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json' },
      extraData: finalPayload
    });
    this.fetchRules();
  }

  async toggleRule(id: number, isActive: boolean) {
    let index = this.rules.findIndex(r => r.id === id);
    if (index !== -1) {
      this.rules[index].is_active = isActive ? 1 : 0;
    }
    let req = http.createHttp();
    await req.request(this.serverUrl, {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json' },
      extraData: { "action": "toggle", "id": id, "is_active": isActive ? 1 : 0 }
    });
  }

  async deleteRule(id: number) {
    let req = http.createHttp();
    await req.request(this.serverUrl, {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json' },
      extraData: { "action": "delete", "id": id }
    });
    this.fetchRules();
  }

  parseType(t: string) {
    if (t === 'ntc_temp') return '宠物 NTC 体温';
    if (t === 'temp') return '环境温度';
    return '环境湿度';
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%').backgroundColor('#F7F9F8')
      Column().width('120%').aspectRatio(1).position({ x: '-30%', y: '-15%' }).radialGradient({ center: ['50%', '50%'], radius: '50%', colors: [['rgba(168, 224, 99, 0.3)', 0.0], ['transparent', 1.0]] })

      Column() {
        Row() {
          Image($r('app.media.previous')).width(24).height(24).fillColor('#2E5C31').onClick(() => router.back())
          Text("智能场景").fontSize(22).fontWeight(600).fontColor('#2E5C31').margin({ left: 16 })
          Blank()
          Text('+').fontSize(36).fontWeight(FontWeight.Lighter).fontColor('#2E5C31').onClick(() => this.dialogController.open())
        }.width('100%').padding({ top: 45, bottom: 15, left: 20, right: 20 }).zIndex(10)

        if (this.isLoading) {
          LoadingProgress().width(40).height(40).color('#439B47').margin({ top: 100 })
        } else if (this.rules.length === 0) {
          Column() {
            Text("暂无自动化场景").fontSize(18).fontColor('#A0AAB2').margin({ bottom: 10 })
            Text("点击右上角 + 创建条件触发规则").fontSize(14).fontColor('#C7C7CC')
          }.layoutWeight(1).justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column({ space: 16 }) {
              ForEach(this.rules, (item: AutoRule, idx: number) => {
                Column() {
                  Row() {
                    Text(item.name).fontSize(18).fontWeight(600).fontColor('#202124')
                    Blank()
                    Toggle({ type: ToggleType.Switch, isOn: Number(item.is_active) === 1 })
                      .selectedColor('#439B47')
                      .onChange((isOn) => this.toggleRule(item.id, isOn))
                  }.width('100%').margin({ bottom: 10 })

                  Row() {
                    Text(`当 ${this.parseType(item.trigger_type)} ${item.operator} ${item.threshold} 时`).fontSize(14).fontColor('#7A8B7C')
                  }.width('100%').margin({ bottom: 6 })

                  Row() {
                    Text(`执行：${item.action_device_id} → ${item.action_state}`).fontSize(14).fontWeight(500).fontColor('#2E5C31')
                    Blank()
                    Text('⋮').fontSize(22).fontColor('#A0AAB2').padding(4)
                      .bindMenu([{ value: '删除规则', action: () => this.deleteRule(item.id) }])
                  }.width('100%').alignItems(VerticalAlign.Bottom)
                }
                .width('100%').padding(20).backgroundColor('rgba(255,255,255,0.8)')
                .borderRadius(20).shadow({ radius: 15, color: 'rgba(0,0,0,0.03)', offsetY: 4 })
              })
            }.padding({ left: 20, right: 20, top: 10, bottom: 40 })
          }.layoutWeight(1).edgeEffect(EdgeEffect.Spring)
        }
      }.width('100%').height('100%')
    }.width('100%').height('100%')
  }
}