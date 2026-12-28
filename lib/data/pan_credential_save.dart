import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/pan_account_store.dart';
import 'package:m3_catvod/data/pan_qr_provider.dart';

/// 扫码成功后的统一落库流程：校验结果 → 写入安全存储 → 真实读回。
///
/// 只有在 [validated] 为 true 时才落库；`false` 表示上游明确拒绝，
/// `null` 表示网络/网关无法确认，不能把“未知”当成登录成功。
/// 落库后必须用 [PanAccountStore.readActiveCredential] 读回精确凭据，
/// 读回失败或不一致都返回失败，不能只依赖写入调用没有抛错。
Future<void> persistPanCredential(
  PanAccountStore accounts, {
  required String providerId,
  required String credential,
  bool? validated = true,
  String validationLabel = '',
}) async {
  final String label = validationLabel.isEmpty ? providerId : validationLabel;
  if (validated == false) {
    throw PanQrCredentialSaveException(
      providerId: providerId,
      stage: 'validate_rejected',
      detail: '$providerId session probe rejected',
      userMessage: '登录成功，但$label登录态校验未通过，请重试',
    );
  }
  if (validated == null) {
    throw PanQrCredentialSaveException(
      providerId: providerId,
      stage: 'validate_unknown',
      detail: '$providerId session probe inconclusive',
      userMessage: '登录成功，但无法确认$label登录态，请检查网络后重试',
    );
  }
  final String clean = credential.trim();
  if (clean.isEmpty) {
    throw PanQrCredentialSaveException(
      providerId: providerId,
      stage: 'persist',
      detail: 'empty credential',
      userMessage: '登录成功，但未取得有效凭据，请重试',
    );
  }
  try {
    await accounts.upsert(providerId, clean);
  } catch (error) {
    throw PanQrCredentialSaveException(
      providerId: providerId,
      stage: 'persist',
      detail: _safeErrorDetail(error),
      userMessage: '登录成功，但保存凭据失败，请重试',
    );
  }
  String? readBack;
  try {
    readBack = await accounts.readActiveCredential(providerId);
  } catch (error) {
    throw PanQrCredentialSaveException(
      providerId: providerId,
      stage: 'readback',
      detail: _safeErrorDetail(error),
      userMessage: '登录成功，但保存后读取凭据失败，请重试',
    );
  }
  if (readBack == null || readBack.trim() != clean) {
    throw PanQrCredentialSaveException(
      providerId: providerId,
      stage: 'readback',
      detail: readBack == null ? 'missing after write' : 'mismatch after write',
      userMessage: '登录成功，但保存后校验凭据失败，请重试',
    );
  }
  debugPrint(
    'PAN QR persisted provider=$providerId '
    '${panQrCredentialKeySummary(clean)}',
  );
}

String _safeErrorDetail(Object error) {
  if (error is PanQrCredentialSaveException) {
    return '${error.stage}:${error.detail}';
  }
  // 只记录异常类型，绝不把可能带有凭据值的异常消息写进日志。
  return error.runtimeType.toString();
}
