//+------------------------------------------------------------------+
//|                                AdaptiveParameterCalculator.mqh    |
//|                        Adaptive Parameter Calculator             |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include "PullbackRecoveryAnalyzer.mqh"

//+------------------------------------------------------------------+
//| Adaptive Parameters Structure                                    |
//+------------------------------------------------------------------+
struct SAdaptiveParameters
{
   double            StopLossDistance;    // ATR multiplier for stop loss
   double            TakeProfitDistance;   // ATR multiplier for take profit
   double            PositionSizeMultiplier; // Position size adjustment
   int               MaxRecoveryBars;     // Maximum bars for recovery
   double            EntryConfidence;      // Entry confidence 0-100
   bool              IsRecoveryTooLong;    // Recovery taking too long
};

//+------------------------------------------------------------------+
//| AdaptiveParameterCalculator Class                               |
//+------------------------------------------------------------------+
class CAdaptiveParameterCalculator
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_atrHandle;
   CPullbackRecoveryAnalyzer* m_recoveryAnalyzer;
   
   // Helper methods
   double            CalculateAdaptiveStop(ENUM_RECOVERY_SCENARIO recovery, double atrValue);
   int               GetMaxRecoveryBarsForTimeframe();
   bool              CheckRecoveryTimeLimit(const SPullbackRecovery &recovery);
   
public:
                     CAdaptiveParameterCalculator();
                    ~CAdaptiveParameterCalculator();
   
   bool              Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                int atrHandle,
                                CPullbackRecoveryAnalyzer* recoveryAnalyzer);
   
   SAdaptiveParameters CalculateParameters(ENUM_RECOVERY_SCENARIO scenario, const SPullbackRecovery &recovery);
   double            GetAdaptiveStopLoss(ENUM_RECOVERY_SCENARIO scenario);
   double            GetAdaptiveTakeProfit(ENUM_RECOVERY_SCENARIO scenario);
   bool              IsRecoveryTakingTooLong(const SPullbackRecovery &recovery);
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CAdaptiveParameterCalculator::CAdaptiveParameterCalculator()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
   m_atrHandle = INVALID_HANDLE;
   m_recoveryAnalyzer = NULL;
}

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CAdaptiveParameterCalculator::~CAdaptiveParameterCalculator()
{
   // Handles managed externally
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CAdaptiveParameterCalculator::Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                             int atrHandle,
                                             CPullbackRecoveryAnalyzer* recoveryAnalyzer)
{
   m_symbol = symbol;
   m_timeframe = tf;
   m_atrHandle = atrHandle;
   m_recoveryAnalyzer = recoveryAnalyzer;
   
   return (m_atrHandle != INVALID_HANDLE && m_recoveryAnalyzer != NULL);
}

//+------------------------------------------------------------------+
//| Calculate Parameters                                              |
//+------------------------------------------------------------------+
SAdaptiveParameters CAdaptiveParameterCalculator::CalculateParameters(ENUM_RECOVERY_SCENARIO scenario, const SPullbackRecovery &recovery)
{
   SAdaptiveParameters params;
   ZeroMemory(params);
   
   double localATR[];
   ArraySetAsSeries(localATR, true);
   if(CopyBuffer(m_atrHandle, 0, 0, 1, localATR) <= 0)
   {
      params.StopLossDistance = 1.5;
      params.TakeProfitDistance = 2.0;
      return params;
   }
   
   // Calculate adaptive stop loss
   params.StopLossDistance = CalculateAdaptiveStop(scenario, localATR[0]);
   
   // Calculate adaptive take profit
   switch(scenario)
   {
      case RECOVERY_STRONG_V:
         params.TakeProfitDistance = 3.0; // Extended targets
         params.PositionSizeMultiplier = 1.5; // Larger position
         break;
      case RECOVERY_SLOW_U:
         params.TakeProfitDistance = 2.0; // Normal targets
         params.PositionSizeMultiplier = 1.0; // Normal position
         break;
      case RECOVERY_CHOPPY:
         params.TakeProfitDistance = 1.5; // Reduced targets
         params.PositionSizeMultiplier = 0.7; // Smaller position
         break;
      case RECOVERY_FAILED:
         params.TakeProfitDistance = 1.0; // Quick exit
         params.PositionSizeMultiplier = 0.5; // Much smaller
         break;
      case RECOVERY_REVERSAL:
         params.TakeProfitDistance = 1.0;
         params.PositionSizeMultiplier = 0.3;
         break;
   }
   
   // Max recovery bars
   params.MaxRecoveryBars = GetMaxRecoveryBarsForTimeframe();
   
   // Check if recovery is taking too long
   params.IsRecoveryTooLong = CheckRecoveryTimeLimit(recovery);
   
   // Entry confidence based on recovery quality
   if(recovery.IsVShaped && recovery.RecoverySpeed > 0.8)
      params.EntryConfidence = 95.0;
   else if(recovery.RecoverySpeed > 0.6)
      params.EntryConfidence = 75.0;
   else if(recovery.RecoverySpeed > 0.4)
      params.EntryConfidence = 55.0;
   else
      params.EntryConfidence = 30.0;
   
   return params;
}

//+------------------------------------------------------------------+
//| Get Adaptive Stop Loss                                           |
//+------------------------------------------------------------------+
double CAdaptiveParameterCalculator::GetAdaptiveStopLoss(ENUM_RECOVERY_SCENARIO scenario)
{
   double atrVal[];
   ArraySetAsSeries(atrVal, true);
   if(CopyBuffer(m_atrHandle, 0, 0, 1, atrVal) <= 0)
      return 1.5;
   
   return CalculateAdaptiveStop(scenario, atrVal[0]);
}

//+------------------------------------------------------------------+
//| Get Adaptive Take Profit                                          |
//+------------------------------------------------------------------+
double CAdaptiveParameterCalculator::GetAdaptiveTakeProfit(ENUM_RECOVERY_SCENARIO scenario)
{
   switch(scenario)
   {
      case RECOVERY_STRONG_V:
         return 3.0;
      case RECOVERY_SLOW_U:
         return 2.0;
      case RECOVERY_CHOPPY:
         return 1.5;
      case RECOVERY_FAILED:
         return 1.0;
      case RECOVERY_REVERSAL:
         return 1.0;
      default:
         return 2.0;
   }
}

//+------------------------------------------------------------------+
//| Is Recovery Taking Too Long                                      |
//+------------------------------------------------------------------+
bool CAdaptiveParameterCalculator::IsRecoveryTakingTooLong(const SPullbackRecovery &recovery)
{
   return CheckRecoveryTimeLimit(recovery);
}

//+------------------------------------------------------------------+
//| Calculate Adaptive Stop                                           |
//+------------------------------------------------------------------+
double CAdaptiveParameterCalculator::CalculateAdaptiveStop(ENUM_RECOVERY_SCENARIO recovery, double atrValue)
{
   switch(recovery)
   {
      case RECOVERY_STRONG_V:
         return 0.3; // Tighter stop (strong momentum protects)
      case RECOVERY_SLOW_U:
         return 0.5; // Normal stop
      case RECOVERY_CHOPPY:
         return 0.8; // Wider stop (more room for noise)
      case RECOVERY_FAILED:
         return 0.2; // Emergency tight stop
      case RECOVERY_REVERSAL:
         return 0.2; // Very tight
      default:
         return 0.5;
   }
}

//+------------------------------------------------------------------+
//| Get Max Recovery Bars For Timeframe                              |
//+------------------------------------------------------------------+
int CAdaptiveParameterCalculator::GetMaxRecoveryBarsForTimeframe()
{
   int periodMinutes = PeriodSeconds(m_timeframe) / 60;
   
   // Maximum allowable recovery times
   if(periodMinutes == 15) // M15
   {
      return 16; // 4 hours
   }
   else if(periodMinutes == 60) // H1
   {
      return 15; // 15 hours
   }
   else if(periodMinutes == 240) // H4
   {
      return 10; // 40 hours
   }
   else if(periodMinutes == 1440) // D1
   {
      return 5; // 5 days
   }
   else
   {
      return 12; // Default
   }
}

//+------------------------------------------------------------------+
//| Check Recovery Time Limit                                         |
//+------------------------------------------------------------------+
bool CAdaptiveParameterCalculator::CheckRecoveryTimeLimit(const SPullbackRecovery &recovery)
{
   int maxBars = GetMaxRecoveryBarsForTimeframe();
   
   // If exceeded → trend weakening significantly
   return (recovery.RecoveryBars > maxBars || recovery.CrossoverDuration > maxBars);
}
//+------------------------------------------------------------------+

