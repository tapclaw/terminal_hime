/// App Channel JSON 协议 — cmd / res / event 三种帧。
///
/// 与 handsoff `src/adapters/channels/app/API.md` 严格对应。
library;

/// QR code payload — 由 `handsoff mobile start` 生成。
class RoomQrPayload {
  const RoomQrPayload({
    required this.relay,
    required this.roomId,
    required this.token,
    required this.authToken,
    required this.channelId,
  });
  final String relay; // ws://... or wss://...
  final String roomId;
  final String token;       // guestToken (relay 房间认证)
  final String authToken;   // App Channel auth.token (claude/codex agent token)
  final String channelId;   // App Channel channel_id

  factory RoomQrPayload.fromJson(Map<String, dynamic> json) {
    if (json['v'] != 1) {
      throw FormatException('unsupported QR version: ${json['v']}');
    }
    return RoomQrPayload(
      relay: json['relay'] as String,
      roomId: json['roomId'] as String,
      token: json['token'] as String,
      authToken: json['authToken'] as String? ?? '',
      channelId: json['channelId'] as String? ?? 'app:mobile',
    );
  }

  Map<String, dynamic> toJson() => {
        'v': 1,
        'relay': relay,
        'roomId': roomId,
        'token': token,
        'authToken': authToken,
        'channelId': channelId,
      };
}

/// SavedConnection — phone 端持久化的配对信息（重连用）。
class SavedConnection {
  const SavedConnection({
    required this.relay,
    required this.roomId,
    required this.token,
    required this.authToken,
    required this.channelId,
  });
  final String relay;
  final String roomId;
  final String token;
  final String authToken; // App Channel auth.token (claude/codex agent token)
  final String channelId;

  Map<String, dynamic> toJson() => {
        'relay': relay,
        'roomId': roomId,
        'token': token,
        'authToken': authToken,
        'channelId': channelId,
      };

  factory SavedConnection.fromJson(Map<String, dynamic> json) {
    return SavedConnection(
      relay: json['relay'] as String,
      roomId: json['roomId'] as String,
      token: json['token'] as String,
      authToken: json['authToken'] as String? ?? '',
      channelId: json['channelId'] as String? ?? 'app:mobile',
    );
  }
}

// ────────────── App Channel 帧 ──────────────

/// 命令帧（client → server）
class CmdFrame {
  CmdFrame({required this.id, required this.name, this.payload = const {}});
  final String id;
  final String name;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => {
        'type': 'cmd',
        'id': id,
        'name': name,
        'payload': payload,
      };
}

/// 响应帧（server → client）
class ResFrame {
  ResFrame({
    required this.id,
    required this.ok,
    this.result,
    this.error,
  });
  final String id;
  final bool ok;
  final Map<String, dynamic>? result;
  final ResError? error;

  factory ResFrame.fromJson(Map<String, dynamic> json) {
    return ResFrame(
      id: json['id'] as String,
      ok: json['ok'] as bool,
      result: json['result'] as Map<String, dynamic>?,
      error: json['error'] != null
          ? ResError.fromJson(json['error'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ResError {
  ResError({required this.code, required this.message});
  final String code;
  final String message;

  factory ResError.fromJson(Map<String, dynamic> json) {
    return ResError(
      code: json['code'] as String? ?? 'UNKNOWN',
      message: json['message'] as String? ?? '',
    );
  }

  @override
  String toString() => '$code: $message';
}

/// 事件帧（server → client，主动推送）
class EventFrame {
  EventFrame({
    required this.eventId,
    required this.name,
    required this.timestamp,
    required this.payload,
  });
  final String eventId;
  final String name;
  final String timestamp;
  final Map<String, dynamic> payload;

  factory EventFrame.fromJson(Map<String, dynamic> json) {
    return EventFrame(
      eventId: json['eventId'] as String? ?? '',
      name: json['name'] as String,
      timestamp: json['timestamp'] as String? ?? '',
      payload: (json['payload'] as Map?)?.cast<String, dynamic>() ?? {},
    );
  }
}

// ────────────── 业务对象 ──────────────

class AgentInfo {
  AgentInfo({
    required this.id,
    required this.title,
    required this.enabled,
    required this.isDefault,
  });
  final String id;
  final String title;
  final bool enabled;
  final bool isDefault;

  factory AgentInfo.fromJson(Map<String, dynamic> json) {
    return AgentInfo(
      id: json['id'] as String,
      title: json['title'] as String? ?? json['id'] as String,
      enabled: json['enabled'] as bool? ?? true,
      isDefault: json['default'] as bool? ?? false,
    );
  }
}

class SessionInfo {
  SessionInfo({
    required this.id,
    required this.agentId,
    this.title,
    this.status,
    this.lastMessageAt,
    this.metadata,
  });
  final String id;
  final String agentId;
  final String? title;
  final String? status;
  final String? lastMessageAt;
  final Map<String, dynamic>? metadata;

  factory SessionInfo.fromJson(Map<String, dynamic> json) {
    return SessionInfo(
      id: json['id'] as String,
      agentId: json['agentId'] as String,
      title: json['title'] as String?,
      status: json['status'] as String?,
      lastMessageAt: json['lastMessageAt'] as String?,
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>(),
    );
  }
}

/// One Claude Code slash command discovered on the gateway's disk.
/// Returned by [AppChannelClient.listCommands].
class CommandInfo {
  CommandInfo({
    required this.id,
    required this.scope,
    required this.body,
    this.description,
  });

  /// What the user types after `/` — e.g. "brainstorm".
  final String id;

  /// Origin of the command ("user", "plugin:<name>").
  final String scope;

  /// The full prompt body (frontmatter stripped). Sent to the agent when the
  /// user picks this command.
  final String body;

  /// Optional one-line description from the command's frontmatter.
  final String? description;

  factory CommandInfo.fromJson(Map<String, dynamic> json) {
    return CommandInfo(
      id: json['id'] as String,
      scope: json['scope'] as String? ?? 'user',
      body: json['body'] as String? ?? '',
      description: json['description'] as String?,
    );
  }
}

class AppMessage {
  AppMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.type,
    required this.text,
    required this.createdAt,
    this.status,
    this.metadata,
  });
  final String id;
  final String sessionId;
  final String role; // 'user' | 'assistant' | 'system'
  final String type; // 'text' | ...
  final String text;
  final String createdAt;
  final String? status;
  final Map<String, dynamic>? metadata;

  factory AppMessage.fromJson(Map<String, dynamic> json) {
    return AppMessage(
      id: json['id'] as String,
      sessionId: json['sessionId'] as String,
      role: json['role'] as String,
      type: json['type'] as String? ?? 'text',
      text: json['text'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
      status: json['status'] as String?,
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>(),
    );
  }
}

/// 服务端推过来的 interaction 请求（权限/问题）
class InteractionRequest {
  InteractionRequest({
    required this.id,
    required this.sessionId,
    required this.type,
    this.title,
    this.description,
    this.toolName,
    this.toolInput,
    this.cwd,
    this.riskLevel,
  });
  final String id;
  final String sessionId;
  final String type; // 'permission' | 'question' | ...
  final String? title;
  final String? description;
  final String? toolName;
  final dynamic toolInput;
  final String? cwd;
  final String? riskLevel;

  factory InteractionRequest.fromJson(Map<String, dynamic> json) {
    return InteractionRequest(
      id: json['id'] as String,
      sessionId: json['sessionId'] as String,
      type: json['type'] as String,
      title: json['title'] as String?,
      description: json['description'] as String?,
      toolName: json['toolName'] as String?,
      toolInput: json['toolInput'],
      cwd: json['cwd'] as String?,
      riskLevel: json['riskLevel'] as String?,
    );
  }
}

/// 用户对 interaction 请求的响应
class InteractionResponse {
  InteractionResponse({
    required this.action, // 'allow' | 'deny' | 'select' | 'input'
    this.message,
    this.selectedValues,
    this.customInput,
    this.permissionUpdates,
  });
  final String action;
  final String? message;
  final List<dynamic>? selectedValues;
  final String? customInput;
  final List<dynamic>? permissionUpdates;

  Map<String, dynamic> toJson() => {
        'action': action,
        if (message != null) 'message': message,
        if (selectedValues != null) 'selectedValues': selectedValues,
        if (customInput != null) 'customInput': customInput,
        if (permissionUpdates != null) 'permissionUpdates': permissionUpdates,
      };
}

/// 应用层事件类型（封装 EventFrame，方便 UI 模式匹配）
sealed class AppEvent {
  const AppEvent();
}

class MessageCreatedEvent extends AppEvent {
  const MessageCreatedEvent({required this.sessionId, required this.message});
  final String sessionId;
  final AppMessage message;
}

class InteractionRequestedEvent extends AppEvent {
  const InteractionRequestedEvent({required this.interaction});
  final InteractionRequest interaction;
}

class AgentFinishedEvent extends AppEvent {
  const AgentFinishedEvent({
    required this.sessionId,
    this.reason,
    this.lastAssistantMessage,
  });
  final String sessionId;
  final String? reason;
  final String? lastAssistantMessage;
}

class SessionCreatedEvent extends AppEvent {
  const SessionCreatedEvent({required this.sessionId});
  final String sessionId;
}

class SessionEndedEvent extends AppEvent {
  const SessionEndedEvent({required this.sessionId, this.reason});
  final String sessionId;
  final String? reason;
}

class ToolStartedEvent extends AppEvent {
  const ToolStartedEvent({
    required this.sessionId,
    required this.callId,
    required this.toolName,
    this.toolInput,
  });
  final String sessionId;
  final String callId;
  final String toolName;
  final Map<String, dynamic>? toolInput;
}

class ToolEndedEvent extends AppEvent {
  const ToolEndedEvent({
    required this.sessionId,
    required this.callId,
    required this.toolName,
    this.output,
    this.error,
  });
  final String sessionId;
  final String callId;
  final String toolName;
  final String? output;
  final String? error;
}

class UnknownEvent extends AppEvent {
  const UnknownEvent({required this.name, required this.payload});
  final String name;
  final Map<String, dynamic> payload;
}

AppEvent parseEvent(EventFrame frame) {
  switch (frame.name) {
    case 'message.created':
      final sessionId = frame.payload['sessionId'] as String? ?? '';
      final msgJson = (frame.payload['message'] as Map).cast<String, dynamic>();
      return MessageCreatedEvent(
        sessionId: sessionId,
        message: AppMessage.fromJson(msgJson),
      );
    case 'interaction.requested':
      final intJson =
          (frame.payload['interaction'] as Map).cast<String, dynamic>();
      return InteractionRequestedEvent(
        interaction: InteractionRequest.fromJson(intJson),
      );
    case 'agent.finished':
      return AgentFinishedEvent(
        sessionId: frame.payload['sessionId'] as String? ?? '',
        reason: frame.payload['reason'] as String?,
        lastAssistantMessage: frame.payload['lastAssistantMessage'] as String?,
      );
    case 'session.created':
      return SessionCreatedEvent(
        sessionId: frame.payload['sessionId'] as String? ?? '',
      );
    case 'session.ended':
      return SessionEndedEvent(
        sessionId: frame.payload['sessionId'] as String? ?? '',
        reason: frame.payload['reason'] as String?,
      );
    case 'tool.started':
      return ToolStartedEvent(
        sessionId: frame.payload['sessionId'] as String? ?? '',
        callId: frame.payload['callId'] as String? ?? '',
        toolName: frame.payload['toolName'] as String? ?? '',
        toolInput: (frame.payload['toolInput'] as Map?)?.cast<String, dynamic>(),
      );
    case 'tool.ended':
      return ToolEndedEvent(
        sessionId: frame.payload['sessionId'] as String? ?? '',
        callId: frame.payload['callId'] as String? ?? '',
        toolName: frame.payload['toolName'] as String? ?? '',
        output: frame.payload['output'] as String?,
        error: frame.payload['error'] as String?,
      );
    default:
      return UnknownEvent(name: frame.name, payload: frame.payload);
  }
}
