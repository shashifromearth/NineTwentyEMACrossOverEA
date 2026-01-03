//+------------------------------------------------------------------+
//|                                    AdaptiveResponseManager.mqh   |
//|                        Adaptive Response Strategies              |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include <Trade\Trade.mqh>
#include "EMATouchClassifier.mqh"
#include "PullbackRecoveryAnalyzer.mqh"

// ENUM_DIRECTION is defined in EMATouchClassifier.mqh

//+------------------------------------------------------------------+
//| Recovery Scenario Enumeration                                    |
//+------------------------------------------------------------------+
enum ENUM_RECOVERY_SCENARIO
{
   RECOVERY_STRONG_V,      // Quick bounce, high volume
   RECOVERY_SLOW_U,        // Gradual recovery
   RECOVERY_CHOPPY,        // Multiple tests, weak
   RECOVERY_FAILED,        // Can't get above EMA
   RECOVERY_REVERSAL       // Continues opposite direction
};

//+------------------------------------------------------------------+
//| Response Action Structure                                        |
//+------------------------------------------------------------------+
struct SResponseAction
{
   double            AddSizePercent;      // Percentage to add (0-100)
   double            CloseSizePercent;   // Percentage to close (0-100)
   double            StopLossAdjustment;  // Stop loss adjustment factor
   double            TargetExtension;     // Target extension factor (1.0 = no change)
   int               ConfidenceLevel;     // 0-100
   string            ActionDescription;   // Description of action
};

//+------------------------------------------------------------------+
//| AdaptiveResponseManager Class                                   |
//+------------------------------------------------------------------+
class CAdaptiveResponseManager
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   CEMATouchClassifier* m_touchClassifier;
   CPullbackRecoveryAnalyzer* m_recoveryAnalyzer;
   CTrade*           m_trade;
   
   // Helper methods
   SResponseAction   HandleHealthyPullback(ENUM_DIRECTION trend, const STouchAnalysis &touch);
   SResponseAction   HandleWeakBounce(ENUM_DIRECTION trend, const STouchAnalysis &touch);
   SResponseAction   HandleFailedTrend(ENUM_DIRECTION trend, const SPullbackRecovery &recovery);
   SResponseAction   HandleVShapedRecovery(ENUM_DIRECTION trend, const SPullbackRecovery &recovery);
   double            CalculateAddSize(ENUM_DIRECTION trend, double baseSize, double confidence);
   double            CalculateStopLoss(ENUM_DIRECTION trend, double emaValue, double atrValue, ENUM_RECOVERY_SCENARIO scenario);
   
public:
                     CAdaptiveResponseManager();
                    ~CAdaptiveResponseManager();
   
   bool              Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                CEMATouchClassifier* touchClassifier,
                                CPullbackRecoveryAnalyzer* recoveryAnalyzer,
                                CTrade* tradePtr);
   
   SResponseAction   GetResponseAction(ENUM_DIRECTION trend, 
                                       const STouchAnalysis &touchAnalysis,
                                       const SPullbackRecovery &recoveryAnalysis);
   ENUM_RECOVERY_SCENARIO ClassifyRecoveryScenario(const SPullbackRecovery &recovery);
   void              ExecuteResponseAction(ulong ticket, const SResponseAction &action, ENUM_DIRECTION trend);
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CAdaptiveResponseManager::CAdaptiveResponseManager()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
   m_touchClassifier = NULL;
   m_recoveryAnalyzer = NULL;
   m_trade = NULL;
}

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CAdaptiveResponseManager::~CAdaptiveResponseManager()
{
   // Pointers managed externally
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CAdaptiveResponseManager::Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                         CEMATouchClassifier* touchClassifier,
                                         CPullbackRecoveryAnalyzer* recoveryAnalyzer,
                                         CTrade* tradePtr)
{
   m_symbol = symbol;
   m_timeframe = tf;
   m_touchClassifier = touchClassifier;
   m_recoveryAnalyzer = recoveryAnalyzer;
   m_trade = tradePtr;
   
   return (m_touchClassifier != NULL && m_recoveryAnalyzer != NULL && m_trade != NULL);
}

//+------------------------------------------------------------------+
//| Get Response Action                                              |
//+------------------------------------------------------------------+
SResponseAction CAdaptiveResponseManager::GetResponseAction(ENUM_DIRECTION trend,
                                                            const STouchAnalysis &touchAnalysis,
                                                            const SPullbackRecovery &recoveryAnalysis)
{
   SResponseAction action;
   ZeroMemory(action);
   
   // Classify recovery scenario
   ENUM_RECOVERY_SCENARIO scenario = ClassifyRecoveryScenario(recoveryAnalysis);
   
   // Determine action based on touch type and recovery
   if(touchAnalysis.TouchType == TOUCH_HEALTHY_SUPPORT && touchAnalysis.IsValidBounce)
   {
      action = HandleHealthyPullback(trend, touchAnalysis);
   }
   else if(touchAnalysis.TouchType == TOUCH_WEAK_SUPPORT)
   {
      action = HandleWeakBounce(trend, touchAnalysis);
   }
   else if(touchAnalysis.TouchType == TOUCH_BREAK_THROUGH || recoveryAnalysis.IsValid == false)
   {
      action = HandleFailedTrend(trend, recoveryAnalysis);
   }
   else if(recoveryAnalysis.IsVShaped)
   {
      action = HandleVShapedRecovery(trend, recoveryAnalysis);
   }
   else
   {
      // Default: hold position
      action.AddSizePercent = 0;
      action.CloseSizePercent = 0;
      action.StopLossAdjustment = 1.0;
      action.TargetExtension = 1.0;
      action.ConfidenceLevel = 50;
      action.ActionDescription = "Hold position - monitoring";
   }
   
   return action;
}

//+------------------------------------------------------------------+
//| Classify Recovery Scenario                                       |
//+------------------------------------------------------------------+
ENUM_RECOVERY_SCENARIO CAdaptiveResponseManager::ClassifyRecoveryScenario(const SPullbackRecovery &recovery)
{
   if(recovery.IsVShaped && recovery.RecoverySpeed > 0.8)
      return RECOVERY_STRONG_V;
   else if(recovery.RecoverySpeed > 0.5 && recovery.RecoverySpeed <= 0.8)
      return RECOVERY_SLOW_U;
   else if(recovery.CrossoverDuration > 5)
      return RECOVERY_CHOPPY;
   else if(!recovery.TrendIntact || recovery.RecoveryBars == 0)
      return RECOVERY_FAILED;
   else if(recovery.MomentumLoss > 80)
      return RECOVERY_REVERSAL;
   else
      return RECOVERY_SLOW_U;
}

//+------------------------------------------------------------------+
//| Handle Healthy Pullback                                          |
//+------------------------------------------------------------------+
SResponseAction CAdaptiveResponseManager::HandleHealthyPullback(ENUM_DIRECTION trend, const STouchAnalysis &touch)
{
   SResponseAction action;
   ZeroMemory(action);
   
   // STRATEGY: Increase position (scale in)
   
   if(touch.TouchCount == 1) // First touch
   {
      // Aggressive scale-in (70% position)
      action.AddSizePercent = 50.0; // Add 50% of original
      action.StopLossAdjustment = 0.7; // Tighter stop (strong momentum protects)
      action.TargetExtension = 1.5; // Extend targets by 50%
      action.ConfidenceLevel = 90;
      action.ActionDescription = "Healthy pullback - Aggressive scale-in";
   }
   else // Second touch
   {
      // Conservative add (30% position)
      action.AddSizePercent = 30.0;
      action.StopLossAdjustment = 0.9;
      action.TargetExtension = 1.2;
      action.ConfidenceLevel = 70;
      action.ActionDescription = "Healthy pullback - Conservative add";
   }
   
   action.CloseSizePercent = 0;
   
   return action;
}

//+------------------------------------------------------------------+
//| Handle Weak Bounce                                                |
//+------------------------------------------------------------------+
SResponseAction CAdaptiveResponseManager::HandleWeakBounce(ENUM_DIRECTION trend, const STouchAnalysis &touch)
{
   SResponseAction action;
   ZeroMemory(action);
   
   // STRATEGY: Defensive management
   
   if(touch.TouchCount >= 3)
   {
      // Multiple touches = lack of conviction
      action.CloseSizePercent = 50.0; // Close 50%
      action.StopLossAdjustment = 0.5; // Tighten stop significantly
      action.TargetExtension = 0.7; // Reduce targets
      action.ConfidenceLevel = 30;
      action.ActionDescription = "Weak bounce - Multiple touches, reduce exposure";
   }
   else
   {
      // Single weak touch
      action.CloseSizePercent = 25.0; // Close 25%
      action.StopLossAdjustment = 0.8; // Slightly tighter stop
      action.TargetExtension = 0.9;
      action.ConfidenceLevel = 50;
      action.ActionDescription = "Weak bounce - Take partial profits";
   }
   
   action.AddSizePercent = 0;
   
   return action;
}

//+------------------------------------------------------------------+
//| Handle Failed Trend                                               |
//+------------------------------------------------------------------+
SResponseAction CAdaptiveResponseManager::HandleFailedTrend(ENUM_DIRECTION trend, const SPullbackRecovery &recovery)
{
   SResponseAction action;
   ZeroMemory(action);
   
   // STRATEGY: Prepare exit or reversal
   
   if(recovery.MomentumLoss > 70)
   {
      // Significant momentum loss
      action.CloseSizePercent = 75.0; // Close 75%
      action.StopLossAdjustment = 0.3; // Very tight stop
      action.TargetExtension = 0.5;
      action.ConfidenceLevel = 10;
      action.ActionDescription = "Failed trend - High momentum loss, prepare exit";
   }
   else
   {
      // Moderate failure
      action.CloseSizePercent = 50.0;
      action.StopLossAdjustment = 0.5;
      action.TargetExtension = 0.7;
      action.ConfidenceLevel = 25;
      action.ActionDescription = "Failed trend - Reduce position";
   }
   
   action.AddSizePercent = 0;
   
   return action;
}

//+------------------------------------------------------------------+
//| Handle V-Shaped Recovery                                          |
//+------------------------------------------------------------------+
SResponseAction CAdaptiveResponseManager::HandleVShapedRecovery(ENUM_DIRECTION trend, const SPullbackRecovery &recovery)
{
   SResponseAction action;
   ZeroMemory(action);
   
   // STRATEGY: High-conviction setup - add aggressively
   
   action.AddSizePercent = 70.0; // Add 70% of original
   action.StopLossAdjustment = 0.6; // Tighter stop (strong momentum)
   action.TargetExtension = 2.0; // Double the targets
   action.ConfidenceLevel = 95;
   action.ActionDescription = "V-shaped recovery - High conviction, aggressive add";
   action.CloseSizePercent = 0;
   
   return action;
}

//+------------------------------------------------------------------+
//| Execute Response Action                                           |
//+------------------------------------------------------------------+
void CAdaptiveResponseManager::ExecuteResponseAction(ulong ticket, const SResponseAction &action, ENUM_DIRECTION trend)
{
   if(m_trade == NULL) return;
   
   // This would be called from the main EA to execute the action
   // Implementation depends on position management system
   
   // Example: Close partial position
   if(action.CloseSizePercent > 0)
   {
      // Would need position info to calculate volume to close
      // This is a placeholder - actual implementation in main EA
   }
   
   // Example: Add to position
   if(action.AddSizePercent > 0)
   {
      // Would need base position size to calculate add size
      // This is a placeholder - actual implementation in main EA
   }
}

//+------------------------------------------------------------------+
//| Calculate Add Size                                               |
//+------------------------------------------------------------------+
double CAdaptiveResponseManager::CalculateAddSize(ENUM_DIRECTION trend, double baseSize, double confidence)
{
   double multiplier = confidence / 100.0;
   return baseSize * multiplier;
}

//+------------------------------------------------------------------+
//| Calculate Stop Loss                                              |
//+------------------------------------------------------------------+
double CAdaptiveResponseManager::CalculateStopLoss(ENUM_DIRECTION trend, double emaValue, double atrValue, ENUM_RECOVERY_SCENARIO scenario)
{
   double stopDistance = 0;
   
   switch(scenario)
   {
      case RECOVERY_STRONG_V:
         stopDistance = atrValue * 0.3; // Tighter stop
         break;
      case RECOVERY_SLOW_U:
         stopDistance = atrValue * 0.5; // Normal stop
         break;
      case RECOVERY_CHOPPY:
         stopDistance = atrValue * 0.8; // Wider stop
         break;
      case RECOVERY_FAILED:
         stopDistance = atrValue * 0.2; // Emergency tight stop
         break;
      default:
         stopDistance = atrValue * 0.5;
   }
   
   if(trend == DIRECTION_BULLISH)
      return emaValue - stopDistance;
   else
      return emaValue + stopDistance;
}
//+------------------------------------------------------------------+

