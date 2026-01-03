//+------------------------------------------------------------------+
//|                                    EMACrossoverHandler.mqh       |
//|                        EMA Crossover Handler Orchestrator        |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include "EMATouchClassifier.mqh"
#include "PullbackRecoveryAnalyzer.mqh"
#include "AdaptiveResponseManager.mqh"
#include "MomentumTransitionAnalyzer.mqh"
#include "PositionManagementMatrix.mqh"
#include "AdaptiveParameterCalculator.mqh"

// ENUM_DIRECTION is defined in EMATouchClassifier.mqh and PullbackRecoveryAnalyzer.mqh

//+------------------------------------------------------------------+
//| Crossover Decision Structure                                     |
//+------------------------------------------------------------------+
struct SCrossoverDecision
{
   ENUM_EMA_TOUCH_TYPE   TouchType;
   ENUM_RECOVERY_SCENARIO RecoveryScenario;
   SResponseAction        ResponseAction;
   SPositionAdjustment    PositionAdjustment;
   SAdaptiveParameters    AdaptiveParams;
   bool                   ShouldEnter;
   bool                   ShouldExit;
   bool                   ShouldAdd;
   bool                   ShouldReduce;
   double                 ConfidenceScore;
   string                 DecisionReason;
};

//+------------------------------------------------------------------+
//| EMACrossoverHandler Class                                       |
//+------------------------------------------------------------------+
class CEMACrossoverHandler
{
private:
   string                        m_symbol;
   ENUM_TIMEFRAMES              m_timeframe;
   
   // Component classes
   CEMATouchClassifier*         m_touchClassifier;
   CPullbackRecoveryAnalyzer*   m_recoveryAnalyzer;
   CAdaptiveResponseManager*    m_responseManager;
   CMomentumTransitionAnalyzer* m_momentumAnalyzer;
   CPositionManagementMatrix*   m_positionMatrix;
   CAdaptiveParameterCalculator* m_paramCalculator;
   
   // Indicator handles (managed externally)
   int                          m_fastEMAHandle;
   int                          m_slowEMAHandle;
   int                          m_rsiHandle;
   int                          m_volumeHandle;
   int                          m_atrHandle;
   int                          m_macdHandle;
   ENUM_TIMEFRAMES              m_higherTF;
   
   // Helper methods
   ENUM_DIRECTION               DetermineTrend();
   SCrossoverDecision           AnalyzeCrossover(ENUM_DIRECTION trend);
   
public:
                                CEMACrossoverHandler();
                               ~CEMACrossoverHandler();
   
   bool                         Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                           int fastEMAHandle, int slowEMAHandle,
                                           int rsiHandle, int volumeHandle, int atrHandle,
                                           int macdHandle, ENUM_TIMEFRAMES higherTF);
   
   void                         SetResponseManager(CAdaptiveResponseManager* manager);
   void                         SetPositionMatrix(CPositionManagementMatrix* posMatrix);
   void                         SetParameterCalculator(CAdaptiveParameterCalculator* calculator);
   
   CEMATouchClassifier*         GetTouchClassifier();
   CPullbackRecoveryAnalyzer*   GetRecoveryAnalyzer();
   
   SCrossoverDecision           ProcessEMACrossover(ulong ticket = 0);
   SCrossoverDecision           ProcessEMATouch(ulong ticket = 0);
   bool                         IsHealthyPullback(ENUM_DIRECTION trend);
   bool                         IsFailedBreakout(ENUM_DIRECTION trend);
   bool                         IsChopZone();
   double                       GetCrossoverConfidence(ENUM_DIRECTION trend);
   void                         ExecuteDecision(ulong ticket, const SCrossoverDecision &decision);
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CEMACrossoverHandler::CEMACrossoverHandler()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
   m_touchClassifier = NULL;
   m_recoveryAnalyzer = NULL;
   m_responseManager = NULL;
   m_momentumAnalyzer = NULL;
   m_positionMatrix = NULL;
   m_paramCalculator = NULL;
   m_fastEMAHandle = INVALID_HANDLE;
   m_slowEMAHandle = INVALID_HANDLE;
   m_rsiHandle = INVALID_HANDLE;
   m_volumeHandle = INVALID_HANDLE;
   m_atrHandle = INVALID_HANDLE;
   m_macdHandle = INVALID_HANDLE;
   m_higherTF = PERIOD_CURRENT;
}

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CEMACrossoverHandler::~CEMACrossoverHandler()
{
   if(m_touchClassifier != NULL) delete m_touchClassifier;
   if(m_recoveryAnalyzer != NULL) delete m_recoveryAnalyzer;
   if(m_responseManager != NULL) delete m_responseManager;
   if(m_momentumAnalyzer != NULL) delete m_momentumAnalyzer;
   if(m_positionMatrix != NULL) delete m_positionMatrix;
   if(m_paramCalculator != NULL) delete m_paramCalculator;
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CEMACrossoverHandler::Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                      int fastEMAHandle, int slowEMAHandle,
                                      int rsiHandle, int volumeHandle, int atrHandle,
                                      int macdHandle, ENUM_TIMEFRAMES higherTF)
{
   m_symbol = symbol;
   m_timeframe = tf;
   m_fastEMAHandle = fastEMAHandle;
   m_slowEMAHandle = slowEMAHandle;
   m_rsiHandle = rsiHandle;
   m_volumeHandle = volumeHandle;
   m_atrHandle = atrHandle;
   m_macdHandle = macdHandle;
   m_higherTF = higherTF;
   
   // Create component classes
   m_touchClassifier = new CEMATouchClassifier();
   m_recoveryAnalyzer = new CPullbackRecoveryAnalyzer();
   m_momentumAnalyzer = new CMomentumTransitionAnalyzer();
   
   // Initialize components
   if(!m_touchClassifier.Initialize(symbol, tf, fastEMAHandle, slowEMAHandle,
                                    rsiHandle, volumeHandle, atrHandle, higherTF))
   {
      Print("Failed to initialize Touch Classifier");
      return false;
   }
   
   if(!m_recoveryAnalyzer.Initialize(symbol, tf, fastEMAHandle, slowEMAHandle,
                                     atrHandle, volumeHandle))
   {
      Print("Failed to initialize Recovery Analyzer");
      return false;
   }
   
   if(!m_momentumAnalyzer.Initialize(symbol, tf, fastEMAHandle, slowEMAHandle,
                                     rsiHandle, volumeHandle, atrHandle,
                                     macdHandle, higherTF))
   {
      Print("Failed to initialize Momentum Analyzer");
      return false;
   }
   
   // Response Manager and Position Matrix need trade/position objects
   // These will be initialized separately in main EA
   
   return true;
}

//+------------------------------------------------------------------+
//| Set Response Manager                                             |
//+------------------------------------------------------------------+
void CEMACrossoverHandler::SetResponseManager(CAdaptiveResponseManager* manager)
{
   m_responseManager = manager;
}

//+------------------------------------------------------------------+
//| Set Position Matrix                                               |
//+------------------------------------------------------------------+
void CEMACrossoverHandler::SetPositionMatrix(CPositionManagementMatrix* posMatrix)
{
   m_positionMatrix = posMatrix;
}

//+------------------------------------------------------------------+
//| Set Parameter Calculator                                          |
//+------------------------------------------------------------------+
void CEMACrossoverHandler::SetParameterCalculator(CAdaptiveParameterCalculator* calculator)
{
   m_paramCalculator = calculator;
}

//+------------------------------------------------------------------+
//| Process EMA Crossover                                             |
//+------------------------------------------------------------------+
SCrossoverDecision CEMACrossoverHandler::ProcessEMACrossover(ulong ticket = 0)
{
   SCrossoverDecision decision;
   ZeroMemory(decision);
   
   ENUM_DIRECTION trend = DetermineTrend();
   
   // Analyze the crossover
   decision = AnalyzeCrossover(trend);
   
   return decision;
}

//+------------------------------------------------------------------+
//| Process EMA Touch                                                 |
//+------------------------------------------------------------------+
SCrossoverDecision CEMACrossoverHandler::ProcessEMATouch(ulong ticket = 0)
{
   SCrossoverDecision decision;
   ZeroMemory(decision);
   
   ENUM_DIRECTION trend = DetermineTrend();
   
   // Analyze touch
   STouchAnalysis touchAnalysis = m_touchClassifier.ClassifyEMATouch(trend, 0);
   decision.TouchType = touchAnalysis.TouchType;
   
   // Analyze recovery
   SPullbackRecovery recovery = m_recoveryAnalyzer.AnalyzePullback(trend);
   
   // Get response action
   if(m_responseManager != NULL)
   {
      decision.ResponseAction = m_responseManager.GetResponseAction(trend, touchAnalysis, recovery);
      decision.RecoveryScenario = m_responseManager.ClassifyRecoveryScenario(recovery);
   }
   
   // Get position adjustment
   if(m_positionMatrix != NULL && ticket > 0)
   {
      decision.PositionAdjustment = m_positionMatrix.GetPositionAdjustment(ticket, decision.RecoveryScenario, recovery);
   }
   
   // Get adaptive parameters
   if(m_paramCalculator != NULL)
   {
      decision.AdaptiveParams = m_paramCalculator.CalculateParameters(decision.RecoveryScenario, recovery);
   }
   
   // Determine actions
   decision.ShouldEnter = (touchAnalysis.TouchType == TOUCH_HEALTHY_SUPPORT && touchAnalysis.IsValidBounce);
   decision.ShouldExit = (touchAnalysis.TouchType == TOUCH_BREAK_THROUGH || !recovery.IsValid);
   decision.ShouldAdd = (decision.ResponseAction.AddSizePercent > 0);
   decision.ShouldReduce = (decision.ResponseAction.CloseSizePercent > 0);
   
   decision.ConfidenceScore = touchAnalysis.ConfidenceScore;
   decision.DecisionReason = "EMA Touch Analysis: " + EnumToString(touchAnalysis.TouchType);
   
   return decision;
}

//+------------------------------------------------------------------+
//| Is Healthy Pullback                                               |
//+------------------------------------------------------------------+
bool CEMACrossoverHandler::IsHealthyPullback(ENUM_DIRECTION trend)
{
   return m_touchClassifier.IsHealthyPullback(trend);
}

//+------------------------------------------------------------------+
//| Is Failed Breakout                                                |
//+------------------------------------------------------------------+
bool CEMACrossoverHandler::IsFailedBreakout(ENUM_DIRECTION trend)
{
   return m_touchClassifier.IsFailedBreakout(trend);
}

//+------------------------------------------------------------------+
//| Is Chop Zone                                                      |
//+------------------------------------------------------------------+
bool CEMACrossoverHandler::IsChopZone()
{
   return m_touchClassifier.IsChopZone();
}

//+------------------------------------------------------------------+
//| Get Crossover Confidence                                          |
//+------------------------------------------------------------------+
double CEMACrossoverHandler::GetCrossoverConfidence(ENUM_DIRECTION trend)
{
   SMomentumAnalysis momentum = m_momentumAnalyzer.CalculateCrossoverMomentum(trend);
   return momentum.OverallScore;
}

//+------------------------------------------------------------------+
//| Execute Decision                                                  |
//+------------------------------------------------------------------+
void CEMACrossoverHandler::ExecuteDecision(ulong ticket, const SCrossoverDecision &decision)
{
   if(ticket == 0) return;
   
   // Execute position adjustments
   if(m_positionMatrix != NULL && decision.PositionAdjustment.CloseSizePercent > 0)
   {
      m_positionMatrix.ExecuteAdjustment(ticket, decision.PositionAdjustment);
   }
}

//+------------------------------------------------------------------+
//| Determine Trend                                                    |
//+------------------------------------------------------------------+
ENUM_DIRECTION CEMACrossoverHandler::DetermineTrend()
{
   double emaFast[], emaSlow[];
   ArraySetAsSeries(emaFast, true);
   ArraySetAsSeries(emaSlow, true);
   
   if(CopyBuffer(m_fastEMAHandle, 0, 0, 1, emaFast) <= 0) return DIRECTION_NEUTRAL;
   if(CopyBuffer(m_slowEMAHandle, 0, 0, 1, emaSlow) <= 0) return DIRECTION_NEUTRAL;
   
   if(emaFast[0] > emaSlow[0])
      return DIRECTION_BULLISH;
   else if(emaFast[0] < emaSlow[0])
      return DIRECTION_BEARISH;
   else
      return DIRECTION_NEUTRAL;
}

//+------------------------------------------------------------------+
//| Analyze Crossover                                                  |
//+------------------------------------------------------------------+
SCrossoverDecision CEMACrossoverHandler::AnalyzeCrossover(ENUM_DIRECTION trend)
{
   SCrossoverDecision decision;
   ZeroMemory(decision);
   
   // Analyze momentum
   SMomentumAnalysis momentum = m_momentumAnalyzer.CalculateCrossoverMomentum(trend);
   decision.ConfidenceScore = momentum.OverallScore;
   
   // Analyze recovery
   SPullbackRecovery recovery = m_recoveryAnalyzer.AnalyzePullback(trend);
   decision.RecoveryScenario = m_responseManager != NULL ? 
                               m_responseManager.ClassifyRecoveryScenario(recovery) : 
                               RECOVERY_SLOW_U;
   
   if(m_paramCalculator != NULL)
      decision.AdaptiveParams = m_paramCalculator.CalculateParameters(decision.RecoveryScenario, recovery);

   // Determine actions
   decision.ShouldEnter = momentum.IsStrongCrossover;
   decision.ShouldExit = momentum.IsWeakCrossover || !recovery.IsValid;
   
   decision.DecisionReason = "Crossover Momentum Score: " + DoubleToString(momentum.OverallScore, 2);
   
   return decision;
}
//+------------------------------------------------------------------+
//| Get touch classifier                                              |
//+------------------------------------------------------------------+
CEMATouchClassifier* CEMACrossoverHandler::GetTouchClassifier()
{
   return m_touchClassifier;
}
//+------------------------------------------------------------------+
//| Get recovery analyzer                                             |
//+------------------------------------------------------------------+
CPullbackRecoveryAnalyzer* CEMACrossoverHandler::GetRecoveryAnalyzer()
{
   return m_recoveryAnalyzer;
}
//+------------------------------------------------------------------+

