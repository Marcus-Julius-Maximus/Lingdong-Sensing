import { promptAction, router } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';

// --- 严格的数据接口声明 ---
interface CommentItem {
  nickname: string;
  content: string;
}

interface MomentItem {
  id: number;
  author_id: number;
  nickname: string;
  avatar_url: string;
  content: string;
  images: string[];
  created_at: string;
  is_mine: boolean;
  like_count: number;
  is_liked: boolean;
  comments: CommentItem[];
}

interface ApiResponse<T> {
  code: number;
  msg: string;
  data?: T;
}

@Component
export struct MomentsTab {
  // 【核心修复1】加入 @Watch 哨兵！只要父组件通知登录成功，立刻触发自动刷新，告别手动下拉！
  @Prop @Watch('onAuthChange') isLoggedIn: boolean;

  @State moments: MomentItem[] = [];
  @State isLoading: boolean = false;
  @State commentInput: string = '';
  @State activeCommentId: number = -1;

  @State greenPosX: string = '-30%';
  @State greenPosY: string = '-15%';
  @State bluePosX: string = '20%';
  @State bluePosY: string = '60%';

  private serverUrl: string = '';

  aboutToAppear() {
    this.startAuroraAnimation();
    if (this.isLoggedIn) {
      this.fetchMoments();
    }
  }

  // 哨兵回调函数：登录状态一改变就自动刷新数据
  onAuthChange() {
    if (this.isLoggedIn) {
      this.fetchMoments();
    }
  }

  onPageShow() {
    this.fetchMoments();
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
    });
  }

  async fetchMoments() {
    if (!this.isLoggedIn) return;
    this.isLoading = true;
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "token": token, "action": "list" },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as ApiResponse<MomentItem[]>;
      if (resData.code === 200 && resData.data) {
        this.moments = resData.data;
      }
    } catch (e) {
      console.error("加载广场失败");
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  // 【核心修复2】采用严格 async/await 确保点赞真实写入数据库
  async toggleLike(momentId: number, index: number) {
    let target = this.moments[index];

    // UI 先行响应，保持极致丝滑
    target.is_liked = !target.is_liked;
    target.like_count += target.is_liked ? 1 : -1;
    this.moments.splice(index, 1, target); // 强制 ArkUI 刷新视图

    // 严格发起网络请求存入数据库
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;
    let httpRequest = http.createHttp();

    try {
      await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "token": token, "action": "like", "moment_id": momentId },
        expectDataType: http.HttpDataType.OBJECT
      });
      // 这里的请求发走后，宝塔服务器的 MySQL 就会真实执行 INSERT/DELETE 语句
    } catch (e) {
      console.error("点赞请求失败", e);
    } finally {
      httpRequest.destroy();
    }
  }

  async submitComment(momentId: number) {
    if (!this.commentInput) return;
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;
    let httpRequest = http.createHttp();

    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: { "token": token, "action": "comment", "moment_id": momentId, "content": this.commentInput },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as ApiResponse<Object>;
      if (resData.code === 200) {
        this.commentInput = '';
        this.activeCommentId = -1;
        this.fetchMoments(); // 评论成功后，重新从数据库拉取一次最新数据！
      }
    } catch(e) {} finally {
      httpRequest.destroy();
    }
  }

  async deleteMoment(momentId: number) {
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;
    let httpRequest = http.createHttp();
    await httpRequest.request(this.serverUrl, {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json' },
      extraData: { "token": token, "action": "delete", "moment_id": momentId }
    });
    this.fetchMoments();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // --- 极光流动背景 ---
      Column().width('100%').height('100%').backgroundColor('#F7F9F8')
      Column()
        .width('120%').aspectRatio(1)
        .position({ x: this.greenPosX, y: this.greenPosY })
        .radialGradient({
          center: ['50%', '50%'], radius: '50%',
          colors: [['rgba(168, 224, 99, 0.45)', 0.0], ['rgba(168, 224, 99, 0.0)', 1.0]]
        })
      Column()
        .width('110%').aspectRatio(1)
        .position({ x: this.bluePosX, y: this.bluePosY })
        .radialGradient({
          center: ['50%', '50%'], radius: '50%',
          colors: [['rgba(86, 204, 242, 0.4)', 0.0], ['rgba(86, 204, 242, 0.0)', 1.0]]
        })

      Column() {
        Row() {
          Text('广场')
            .fontSize(22).fontWeight(600).fontColor('#2E5C31').letterSpacing(0.5)
        }
        .width('100%').padding({ top: 60, bottom: 5, left: 18, right: 18 }).zIndex(10)

        if (!this.isLoggedIn) {
          Column() {
            Text('开启智能宠物生活').fontSize(15).fontColor('#7A8B7C').margin({ bottom: 15 })
            Button('立即登录')
              .linearGradient({ angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] })
              .borderRadius(999)
              .onClick(() => router.pushUrl({ url: 'pages/LoginPage' }))
              .width(130).height(36)
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        } else {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Refresh({ refreshing: $$this.isLoading }) {
              List({ space: 12 }) {
                ListItem() { Row().height(2) }

                ForEach(this.moments, (item: MomentItem, index: number) => {
                  ListItem() {
                    Column() {
                      // 头部信息
                      Row() {
                        Image(item.avatar_url || $rawfile('Marcus.png'))
                          .width(32).height(32).borderRadius(16).margin({ right: 10 }).objectFit(ImageFit.Cover)

                        Column() {
                          Text(item.nickname).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#2C3E50')
                          Text(item.created_at.split(' ')[0]).fontSize(11).fontColor('#7F8C8D').margin({ top: 1 })
                        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

                        if (item.is_mine) {
                          Text('删除')
                            .fontSize(11).fontColor('#E74C3C')
                            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                            .backgroundColor('rgba(231, 76, 60, 0.1)').borderRadius(10)
                            .onClick(() => this.deleteMoment(item.id))
                        }
                      }.width('100%').margin({ bottom: 8 })

                      // 文本正文
                      if (item.content) {
                        Text(item.content)
                          .fontSize(14).lineHeight(20).fontColor('#2C3E50')
                          .maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis })
                          .margin({ bottom: 10 }).width('100%')
                      }

                      // 图片排版
                      if (item.images && item.images.length > 0) {
                        Flex({ wrap: FlexWrap.Wrap, space: { main: { value: 6, unit: 1 }, cross: { value: 6, unit: 1 } } }) {
                          ForEach(item.images, (img: string) => {
                            Image(img)
                              .width(item.images.length === 1 ? 140 : (item.images.length <= 4 ? '48%' : '31%'))
                              .aspectRatio(1).objectFit(ImageFit.Cover).borderRadius(8)
                          })
                        }
                        .width('100%').margin({ bottom: 10 })
                      }

                      // 互动区 (评论、点赞药丸)
                      Row({ space: 10 }) {
                        Blank()

                        Row() {
                          Image($r('app.media.ic_chat'))
                            .width(16).height(16).margin({ right: 4 }).objectFit(ImageFit.Contain)
                          Text(item.comments.length.toString()).fontSize(12).fontColor('#34495E')
                        }
                        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                        .backgroundColor('rgba(255, 255, 255, 0.6)').borderRadius(999)
                        .onClick(() => this.activeCommentId = this.activeCommentId === item.id ? -1 : item.id)

                        Row() {
                          Image(item.is_liked ? $r('app.media.ic_heart_filled') : $r('app.media.ic_heart_outline'))
                            .width(16).height(16).margin({ right: 4 }).objectFit(ImageFit.Contain)
                          Text(item.like_count.toString()).fontSize(12).fontColor(item.is_liked ? '#E74C3C' : '#34495E')
                        }
                        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                        .backgroundColor(item.is_liked ? 'rgba(231, 76, 60, 0.1)' : 'rgba(255, 255, 255, 0.6)')
                        .borderRadius(999)
                        .onClick(() => this.toggleLike(item.id, index))
                      }.width('100%')

                      // 评论输入与展示面板
                      if (this.activeCommentId === item.id || (item.comments && item.comments.length > 0)) {
                        Column() {
                          if (item.comments && item.comments.length > 0) {
                            ForEach(item.comments, (c: CommentItem) => {
                              Text() {
                                Span(c.nickname + ': ').fontColor('#439B47').fontWeight(FontWeight.Medium)
                                Span(c.content).fontColor('#2C3E50')
                              }.fontSize(13).lineHeight(18).width('100%').margin({ bottom: 4 })
                            })
                          }

                          if (this.activeCommentId === item.id) {
                            Row() {
                              TextInput({ placeholder: '友善回复...', text: this.commentInput })
                                .layoutWeight(1).height(34)
                                .backgroundColor('rgba(255, 255, 255, 0.7)').borderRadius(999)
                                .fontSize(13).padding({ left: 14, right: 14 })
                                .onChange((v) => this.commentInput = v)

                              Button('发送')
                                .height(34).margin({ left: 8 }).borderRadius(999)
                                .fontSize(13).fontColor(Color.White)
                                .linearGradient({ angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] })
                                .shadow({ radius: 8, color: 'rgba(67, 155, 71, 0.3)', offsetY: 2 })
                                .onClick(() => this.submitComment(item.id))
                            }.width('100%').margin({ top: 6 })
                          }
                        }
                        .width('100%').backgroundColor('rgba(255, 255, 255, 0.35)')
                        .padding(10).borderRadius(12).margin({ top: 10 })
                      }
                    }
                    .width('100%').backgroundColor('rgba(255, 255, 255, 0.65)')
                    .backgroundBlurStyle(BlurStyle.Thin)
                    .padding(14).borderRadius(20)
                    .border({ width: 1.5, color: 'rgba(255, 255, 255, 0.9)' })
                    .shadow({ radius: 15, color: 'rgba(0, 0, 0, 0.04)', offsetY: 4 })
                  }
                  .padding({ left: 14, right: 14 })
                })

                ListItem() { Row().width('100%').height(80) }
              }
            }
            .onRefreshing(() => {
              this.fetchMoments();
            })
            .width('100%').height('100%')

            // --- 悬浮发布按钮 ---
            Button('+')
              .type(ButtonType.Circle)
              .width(56).height(56)
              .fontSize(34).fontWeight(FontWeight.Lighter).fontColor(Color.White)
              .linearGradient({ angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] })
              .shadow({ radius: 12, color: 'rgba(67, 155, 71, 0.4)', offsetY: 4 })
              .margin({ bottom: 25, right: 20 })
              .onClick(() => {
                router.pushUrl({ url: 'pages/MomentsPublish' });
              })
          }
          .layoutWeight(1)
        }
      }
      .width('100%').height('100%')
    }
    .width('100%').height('100%')
  }
}