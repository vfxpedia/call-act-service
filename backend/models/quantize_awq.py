#!/usr/bin/env python3
"""
AWQ 4-bit Quantization Script for Kanana Models

Quantizes HuggingFace models using AutoAWQ with Korean calibration data.
Produces models compatible with vLLM inference.

Usage:
    python quantize_awq.py --model-path kanana-8B --output-path kanana-8B-awq
    python quantize_awq.py --model-path kanana-analysis --output-path kanana-analysis-awq
"""

import argparse
import os
import sys
import time
import warnings

# ==============================================================
# Fix: Patch transformers for AutoAWQ compatibility
# AutoAWQ 0.2.9 expects PytorchGELUTanh which was renamed in
# newer transformers versions (>4.51.3) to GELUTanh.
# ==============================================================
import transformers.activations as _act
if not hasattr(_act, "PytorchGELUTanh"):
    if hasattr(_act, "GELUTanh"):
        _act.PytorchGELUTanh = _act.GELUTanh
        print("[PATCH] Aliased transformers.activations.PytorchGELUTanh -> GELUTanh")
    else:
        warnings.warn("Cannot find GELUTanh in transformers.activations; AutoAWQ may fail.")

warnings.filterwarnings("ignore", category=DeprecationWarning, module="awq")

from awq import AutoAWQForCausalLM
from transformers import AutoTokenizer
import torch


# ==============================================================
# Korean Calibration Dataset
# Diverse Korean sentences for credit card / financial service domain.
# ==============================================================
KOREAN_CALIBRATION_DATA = [
    "안녕하세요, 카드 관련 문의가 있어서 전화드렸습니다.",
    "네, 고객님. 어떤 도움이 필요하신가요?",
    "카드 분실 신고를 하고 싶습니다. 어떻게 하면 되나요?",
    "카드 분실 시에는 즉시 분실 신고를 하시는 것이 좋습니다. 본인 확인 후 처리해 드리겠습니다.",
    "신용카드 혜택에 대해 알려주세요. 연회비는 얼마인가요?",
    "해당 카드는 국내외 가맹점에서 결제 금액의 1.5%를 포인트로 적립해 드립니다.",
    "전월 실적 조건이 30만원 이상이면 주요 혜택을 받으실 수 있습니다.",
    "교통카드 기능이 포함되어 있어 대중교통 이용 시 자동으로 할인됩니다.",
    "이번 달 카드 청구금액이 얼마인지 확인하고 싶습니다.",
    "결제일은 매월 15일이며, 대금은 지정하신 계좌에서 자동 출금됩니다.",
    "할부 결제로 변경하고 싶은데, 무이자 할부가 가능한가요?",
    "3개월 무이자 할부는 5만원 이상 결제 시 적용 가능합니다.",
    "적립된 포인트를 현금으로 전환할 수 있나요?",
    "포인트는 1포인트당 1원으로 계산되며, 최소 5,000포인트부터 전환 가능합니다.",
    "이번 달 특별 프로모션으로 온라인 쇼핑몰에서 10% 추가 할인이 적용됩니다.",
    "마일리지 적립 카드로 항공권 구매 시 마일리지가 이중으로 적립됩니다.",
    "카드론 신청을 하고 싶습니다. 금리와 한도가 어떻게 되나요?",
    "현재 고객님의 신용등급 기준으로 연 이자율 5.9%에 최대 3,000만원까지 가능합니다.",
    "해외 결제 시 환율은 어떻게 적용되나요?",
    "해외 결제는 국제 브랜드사의 기준 환율에 해외 이용 수수료 1%가 가산됩니다.",
    "카드 비밀번호를 변경하고 싶습니다.",
    "비밀번호 변경은 가까운 ATM기기 또는 영업점에서 본인 확인 후 가능합니다.",
    "모바일 간편결제 등록은 어떻게 하나요?",
    "앱을 다운로드하신 후 카드 등록과 본인 인증을 완료하시면 바로 사용 가능합니다.",
    "신용카드 이용약관에 따라 연체 시 연체이자가 부과될 수 있습니다.",
    "카드 해지를 원하시면 미결제 금액을 모두 상환하신 후 해지 신청이 가능합니다.",
    "개인정보 보호법에 따라 고객님의 정보는 안전하게 관리됩니다.",
    "분쟁이 발생한 경우 금융감독원에 민원을 제기하실 수 있습니다.",
    "고객님, 지금 통화 가능하신가요? 카드 이용 관련 안내 드리겠습니다.",
    "네, 말씀하세요. 어떤 내용인가요?",
    "고객님께서 신청하신 카드가 발급 완료되어 안내 드립니다.",
    "배송은 보통 영업일 기준 3~5일 정도 소요됩니다.",
    "앱에서 카드 등록이 안 되는데 어떻게 해야 하나요?",
    "앱을 최신 버전으로 업데이트하시고, 캐시를 삭제한 후 다시 시도해 보세요.",
    "온라인 결제 시 인증 오류가 발생합니다.",
    "공인인증서 또는 간편 비밀번호 인증을 다시 설정해 보시기 바랍니다.",
    "저희 카드사에서는 고객님의 소비 패턴을 분석하여 맞춤형 혜택을 제공하고 있으며, 매월 다양한 프로모션과 이벤트를 통해 더 많은 할인과 적립 혜택을 드리고 있습니다. 자세한 내용은 홈페이지 또는 모바일 앱에서 확인하실 수 있습니다.",
    "최근 금융위원회에서 발표한 카드 수수료 인하 정책에 따라, 영세 가맹점의 카드 수수료율이 기존 1.5%에서 0.8%로 인하되었습니다. 이는 소상공인의 부담을 줄이기 위한 정부 정책의 일환입니다.",
    "인공지능 기반 상담 시스템을 도입하여 24시간 고객 상담이 가능해졌습니다. 음성 인식과 자연어 처리 기술을 활용하여 고객님의 문의에 신속하고 정확하게 답변해 드리겠습니다.",
    "하나카드의 주요 상품으로는 하나카드 원큐페이, 하나 원큐 카드, VIVA카드 등이 있으며, 각 카드별로 다양한 할인 혜택과 포인트 적립 프로그램을 제공하고 있습니다.",
]


def parse_args():
    parser = argparse.ArgumentParser(description="AWQ 4-bit quantization for Kanana models")
    parser.add_argument("--model-path", type=str, required=True, help="Path to the source model (relative or absolute)")
    parser.add_argument("--output-path", type=str, required=True, help="Path for quantized output model")
    parser.add_argument("--w-bit", type=int, default=4, help="Quantization bit width (default: 4)")
    parser.add_argument("--group-size", type=int, default=128, help="Quantization group size (default: 128)")
    parser.add_argument("--zero-point", action="store_true", default=True, help="Use zero point (default: True)")
    parser.add_argument("--version", type=str, default="GEMM", choices=["GEMM", "GEMV"], help="AWQ kernel version (default: GEMM)")
    parser.add_argument("--calib-size", type=int, default=None, help="Number of calibration samples to use")
    parser.add_argument("--dry-run", action="store_true", help="Only load model without quantizing")
    return parser.parse_args()


def resolve_path(path: str) -> str:
    """Resolve a path relative to the script directory if not absolute."""
    if os.path.isabs(path):
        return path
    script_dir = os.path.dirname(os.path.abspath(__file__))
    return os.path.join(script_dir, path)


def print_gpu_info():
    """Print GPU memory information."""
    if torch.cuda.is_available():
        for i in range(torch.cuda.device_count()):
            total = torch.cuda.get_device_properties(i).total_memory / (1024**3)
            reserved = torch.cuda.memory_reserved(i) / (1024**3)
            allocated = torch.cuda.memory_allocated(i) / (1024**3)
            print(f"  GPU {i} ({torch.cuda.get_device_name(i)}): "
                  f"{total:.1f}GB total, {reserved:.1f}GB reserved, {allocated:.1f}GB allocated")
    else:
        print("  No CUDA GPU available!")


def main():
    args = parse_args()
    model_path = resolve_path(args.model_path)
    output_path = resolve_path(args.output_path)

    print("=" * 70)
    print("AWQ 4-bit Quantization")
    print("=" * 70)
    print(f"  Source model : {model_path}")
    print(f"  Output path  : {output_path}")
    print(f"  Config       : w_bit={args.w_bit}, group_size={args.group_size}, "
          f"zero_point={args.zero_point}, version={args.version}")
    print(f"  Calibration  : {len(KOREAN_CALIBRATION_DATA)} Korean sentences")
    print()

    # Verify source model exists
    if not os.path.exists(model_path):
        print(f"ERROR: Model path does not exist: {model_path}")
        sys.exit(1)

    if not os.path.exists(os.path.join(model_path, "config.json")):
        print(f"ERROR: No config.json found in: {model_path}")
        sys.exit(1)

    # GPU info
    print("GPU Information:")
    print_gpu_info()
    print()

    # Quantization config
    quant_config = {
        "zero_point": args.zero_point,
        "q_group_size": args.group_size,
        "w_bit": args.w_bit,
        "version": args.version,
    }

    # Prepare calibration data
    calib_data = KOREAN_CALIBRATION_DATA
    if args.calib_size is not None:
        calib_data = calib_data[:args.calib_size]
    print(f"Using {len(calib_data)} calibration samples")

    # Step 1: Load model
    print()
    print(f"[1/4] Loading model from: {model_path}")
    t0 = time.time()
    model = AutoAWQForCausalLM.from_pretrained(
        model_path,
        safetensors=True,
        device_map="auto",
    )
    t1 = time.time()
    print(f"  Model loaded in {t1 - t0:.1f}s")
    print(f"  Model type: {model.model.config.model_type}")
    print(f"  Hidden size: {model.model.config.hidden_size}")
    print(f"  Num layers: {model.model.config.num_hidden_layers}")
    print(f"  Vocab size: {model.model.config.vocab_size}")

    # Step 2: Load tokenizer
    print()
    print(f"[2/4] Loading tokenizer from: {model_path}")
    tokenizer = AutoTokenizer.from_pretrained(model_path, trust_remote_code=True)
    print(f"  Tokenizer loaded. Vocab size: {tokenizer.vocab_size}")

    if args.dry_run:
        print()
        print("DRY RUN complete. Exiting without quantization.")
        return

    # Step 3: Quantize
    print()
    print(f"[3/4] Quantizing model (this may take 30-60 minutes)...")
    print(f"  Config: {quant_config}")
    t2 = time.time()
    model.quantize(
        tokenizer,
        quant_config=quant_config,
        calib_data=calib_data,
    )
    t3 = time.time()
    print(f"  Quantization completed in {t3 - t2:.1f}s ({(t3 - t2) / 60:.1f} min)")

    # Step 4: Save
    print()
    print(f"[4/4] Saving quantized model to: {output_path}")
    os.makedirs(output_path, exist_ok=True)
    t4 = time.time()
    model.save_quantized(output_path)
    tokenizer.save_pretrained(output_path)
    t5 = time.time()
    print(f"  Model saved in {t5 - t4:.1f}s")

    # Summary
    print()
    print("=" * 70)
    print("Quantization Complete!")
    print("=" * 70)
    total_time = t5 - t0
    print(f"  Total time: {total_time:.1f}s ({total_time / 60:.1f} min)")
    print(f"  Output: {output_path}")

    # Show output files
    output_files = os.listdir(output_path)
    total_size = sum(
        os.path.getsize(os.path.join(output_path, f))
        for f in output_files if os.path.isfile(os.path.join(output_path, f))
    )
    print(f"  Output files ({len(output_files)} files, {total_size / (1024**3):.2f} GB):")
    for f in sorted(output_files):
        fpath = os.path.join(output_path, f)
        if os.path.isfile(fpath):
            fsize = os.path.getsize(fpath) / (1024**2)
            print(f"    {f} ({fsize:.1f} MB)")

    print()
    print("To use with vLLM:")
    print(f"  vllm serve {output_path} --quantization awq")
    print()


if __name__ == "__main__":
    main()
