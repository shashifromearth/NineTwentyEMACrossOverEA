//+------------------------------------------------------------------+
//|                                    PullbackRecoveryAnalyzer.mqh  |
//|                        Pullback Crossover Recovery System         |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include "EMATouchClassifier.mqh"

//+------------------------------------------------------------------+
//| Pullback Recovery Result Structure                               |
//+------------------------------------------------------------------+
struct SPullbackRecovery
{
   bool              IsValid;           // Is this a valid pullback?
   double            MaxRetracement;    // Maximum retracement percentage
   int               RecoveryBars;      // Bars to recover above EMA
   double            MomentumLoss;    // How much momentum was lost (0-100%)
   bool              TrendIntact;       // Is original trend still valid?
   double            RecoverySpeed;    // Speed of recovery (0-1)
   int               CrossoverDuration; // Bars in crossover state
   bool              IsVShaped;         // V-shaped recovery pattern
   double            ConfidenceScore;  // Overall confidence 0-100
};

//+------------------------------------------------------------------+
//| PullbackRecoveryAnalyzer Class                                  |
//+------------------------------------------------------------------+
class CPullbackRecoveryAnalyzer
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_fastEMAHandle;
   int               m_slowEMAHandle;
   int               m_atrHandle;
   int               m_volumeHandle;
   
   // Helper methods
   double            CalculateFibonacciRetracement(double high, double low, double current);
   int               FindCrossoverStart(int maxBars);
   double            CalculateRecoverySpeed(int recoveryBars, double retracementDepth);
   bool              IsShallowCrossover(int duration);
   bool              IsDeepCrossover(int duration);
   
public:
                     CPullbackRecoveryAnalyzer();
                    ~CPullbackRecoveryAnalyzer();
   
   bool              Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                int fastEMAHandle, int slowEMAHandle,
                                int atrHandle, int volumeHandle);
   
   SPullbackRecovery AnalyzePullback(ENUM_DIRECTION originalTrend);
   bool              IsVShapedRecovery();
   double            GetRecoverySpeed();
   bool              IsRecoveryTakingTooLong(int maxBars);
   double            CalculateTrendResilience();
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CPullbackRecoveryAnalyzer::CPullbackRecoveryAnalyzer()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
   m_fastEMAHandle = INVALID_HANDLE;
   m_slowEMAHandle = INVALID_HANDLE;
   m_atrHandle = INVALID_HANDLE;
   m_volumeHandle = INVALID_HANDLE;
}

//+------------------------------------------------------------------+
//| Destructor                                                       |
//+------------------------------------------------------------------+
CPullbackRecoveryAnalyzer::~CPullbackRecoveryAnalyzer()
{
   // Handles managed externally
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CPullbackRecoveryAnalyzer::Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                          int fastEMAHandle, int slowEMAHandle,
                                          int atrHandle, int volumeHandle)
{
   m_symbol = symbol;
   m_timeframe = tf;
   m_fastEMAHandle = fastEMAHandle;
   m_slowEMAHandle = slowEMAHandle;
   m_atrHandle = atrHandle;
   m_volumeHandle = volumeHandle;
   
   return (m_fastEMAHandle != INVALID_HANDLE && m_slowEMAHandle != INVALID_HANDLE);
}

//+------------------------------------------------------------------+
//| Analyze Pullback                                                 |
//+------------------------------------------------------------------+
SPullbackRecovery CPullbackRecoveryAnalyzer::AnalyzePullback(ENUM_DIRECTION originalTrend)
{
   SPullbackRecovery recovery;
   ZeroMemory(recovery);
   
   // Get EMA values
   double fastLoc[], slowLoc[];
   ArraySetAsSeries(fastLoc, true);
   ArraySetAsSeries(slowLoc, true);
   
   if(CopyBuffer(m_fastEMAHandle, 0, 0, 20, fastLoc) <= 0) return recovery;
   if(CopyBuffer(m_slowEMAHandle, 0, 0, 20, slowLoc) <= 0) return recovery;
   
   // Get price data
   double high[], low[], close[];
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   
   if(CopyHigh(m_symbol, m_timeframe, 0, 20, high) <= 0) return recovery;
   if(CopyLow(m_symbol, m_timeframe, 0, 20, low) <= 0) return recovery;
   if(CopyClose(m_symbol, m_timeframe, 0, 20, close) <= 0) return recovery;
   
   // Find the original move high/low
   double originalHigh = high[ArrayMaximum(high, 0, 20)];
   double originalLow = low[ArrayMinimum(low, 0, 20)];
   double originalMove = originalHigh - originalLow;
   
   if(originalMove <= 0) return recovery;
   
   // Find crossover start
   int crossoverStart = FindCrossoverStart(20);
   recovery.CrossoverDuration = crossoverStart;
   
   // Calculate maximum retracement
   if(originalTrend == DIRECTION_BULLISH)
   {
      double pullbackLow = low[ArrayMinimum(low, 0, crossoverStart + 1)];
      recovery.MaxRetracement = ((originalHigh - pullbackLow) / originalMove) * 100.0;
   }
   else
   {
      double pullbackHigh = high[ArrayMaximum(high, 0, crossoverStart + 1)];
      recovery.MaxRetracement = ((pullbackHigh - originalLow) / originalMove) * 100.0;
   }
   
   // Check if trend recovered
   bool recovered = false;
   int recoveryBars = 0;
   
   if(originalTrend == DIRECTION_BULLISH)
   {
      // Check if fast EMA recovered above slow EMA
      if(fastLoc[0] > slowLoc[0])
      {
         recovered = true;
         // Find when recovery happened
         for(int i = 1; i < crossoverStart + 5; i++)
         {
            if(fastLoc[i] > slowLoc[i])
            {
               recoveryBars = i;
               break;
            }
         }
      }
   }
   else
   {
      // Check if fast EMA recovered below slow EMA
      if(fastLoc[0] < slowLoc[0])
      {
         recovered = true;
         for(int i = 1; i < crossoverStart + 5; i++)
         {
            if(fastLoc[i] < slowLoc[i])
            {
               recoveryBars = i;
               break;
            }
         }
      }
   }
   
   recovery.RecoveryBars = recoveryBars;
   recovery.TrendIntact = recovered;
   
   // Calculate recovery speed
   if(recovered && recoveryBars > 0)
   {
      recovery.RecoverySpeed = CalculateRecoverySpeed(recoveryBars, recovery.MaxRetracement);
   }
   
   // Calculate momentum loss
   double currentMomentum = MathAbs(fastLoc[0] - slowLoc[0]);
   double originalMomentum = 0;
   if(crossoverStart < 20)
   {
      originalMomentum = MathAbs(fastLoc[crossoverStart] - slowLoc[crossoverStart]);
   }
   
   if(originalMomentum > 0)
   {
      recovery.MomentumLoss = ((originalMomentum - currentMomentum) / originalMomentum) * 100.0;
   }
   
   // Decision matrix
   bool shallowCross = IsShallowCrossover(recovery.CrossoverDuration);
   bool deepCross = IsDeepCrossover(recovery.CrossoverDuration);
   
   if(recovery.MaxRetracement <= 50.0 && shallowCross && recovery.RecoverySpeed > 0.6)
   {
      recovery.IsValid = true;
      recovery.ConfidenceScore = 85.0;
   }
   else if(recovery.MaxRetracement <= 61.8 && !deepCross && recovery.RecoverySpeed > 0.4)
   {
      recovery.IsValid = true;
      recovery.ConfidenceScore = 65.0;
   }
   else if(recovery.MaxRetracement > 61.8 || deepCross || recovery.RecoverySpeed < 0.3)
   {
      recovery.IsValid = false;
      recovery.ConfidenceScore = 20.0;
   }
   else
   {
      recovery.IsValid = false;
      recovery.ConfidenceScore = 40.0;
   }
   
   // Check for V-shaped recovery
   recovery.IsVShaped = IsVShapedRecovery();
   if(recovery.IsVShaped)
   {
      recovery.ConfidenceScore = MathMin(100.0, recovery.ConfidenceScore + 15.0);
   }
   
   return recovery;
}

//+------------------------------------------------------------------+
//| Is V-Shaped Recovery                                             |
//+------------------------------------------------------------------+
bool CPullbackRecoveryAnalyzer::IsVShapedRecovery()
{
   SPullbackRecovery recovery = AnalyzePullback(DIRECTION_BULLISH); // Will check both
   
   // V-shaped criteria:
   // 1. Crossover duration: 1-3 bars maximum
   // 2. Recovery speed > 0.7
   // 3. Volume pattern: spike on crossover, higher spike on recovery
   
   if(recovery.CrossoverDuration <= 3 && recovery.RecoverySpeed > 0.7)
   {
      // Check volume pattern
      double volBuf[];
      ArraySetAsSeries(volBuf, true);
      if(CopyBuffer(m_volumeHandle, 0, 0, 10, volBuf) > 0)
      {
         double avgVolume = 0;
         for(int i = 3; i < 10; i++)
         {
            avgVolume += volBuf[i];
         }
         avgVolume /= 7.0;
         
         // Volume spike on recovery
         if(volBuf[0] > avgVolume * 1.5)
         {
            return true;
         }
      }
      else
      {
         return true; // Can't check volume, assume V-shaped based on other criteria
      }
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Get Recovery Speed                                               |
//+------------------------------------------------------------------+
double CPullbackRecoveryAnalyzer::GetRecoverySpeed()
{
   SPullbackRecovery recovery = AnalyzePullback(DIRECTION_BULLISH);
   return recovery.RecoverySpeed;
}

//+------------------------------------------------------------------+
//| Is Recovery Taking Too Long                                      |
//+------------------------------------------------------------------+
bool CPullbackRecoveryAnalyzer::IsRecoveryTakingTooLong(int maxBars)
{
   SPullbackRecovery recovery = AnalyzePullback(DIRECTION_BULLISH);
   
   // Maximum allowable recovery times depend on timeframe
   int periodMinutes = PeriodSeconds(m_timeframe) / 60;
   
   int maxRecoveryBars = 0;
   if(periodMinutes == 15) // M15
   {
      maxRecoveryBars = 16; // 4 hours
   }
   else if(periodMinutes == 60) // H1
   {
      maxRecoveryBars = 15; // 15 hours
   }
   else if(periodMinutes == 240) // H4
   {
      maxRecoveryBars = 10; // 40 hours
   }
   else
   {
      maxRecoveryBars = maxBars;
   }
   
   return (recovery.RecoveryBars > maxRecoveryBars || recovery.CrossoverDuration > maxRecoveryBars);
}

//+------------------------------------------------------------------+
//| Calculate Trend Resilience                                       |
//+------------------------------------------------------------------+
double CPullbackRecoveryAnalyzer::CalculateTrendResilience()
{
   SPullbackRecovery recovery = AnalyzePullback(DIRECTION_BULLISH);
   
   // Components:
   // 1. Pullback Depth: shallower = more resilient (50 - pullback%)
   // 2. Recovery Speed: faster = more resilient (recoverySpeed × 20)
   // 3. Volume Support: higher on bounces = more resilient (volumeRatio × 15)
   // 4. EMA Stack Order: all EMAs aligned = more resilient (alignment × 15)
   
   double pullbackScore = MathMax(0, 50.0 - recovery.MaxRetracement);
   double recoveryScore = recovery.RecoverySpeed * 20.0;
   
   // Volume ratio
   double volBuf2[];
   ArraySetAsSeries(volBuf2, true);
   double volumeRatio = 1.0;
   if(CopyBuffer(m_volumeHandle, 0, 0, 20, volBuf2) > 0)
   {
      double avgVolume = 0;
      for(int i = 1; i < 20; i++)
      {
         avgVolume += volBuf2[i];
      }
      avgVolume /= 19.0;
      if(avgVolume > 0)
         volumeRatio = volBuf2[0] / avgVolume;
   }
   double volumeScore = MathMin(15.0, volumeRatio * 7.5);
   
   // EMA alignment (simplified - would need higher TF data)
   double alignmentScore = recovery.TrendIntact ? 15.0 : 0.0;
   
   double resilience = pullbackScore + recoveryScore + volumeScore + alignmentScore;
   
   return MathMax(0, MathMin(100, resilience));
}

//+------------------------------------------------------------------+
//| Calculate Fibonacci Retracement                                  |
//+------------------------------------------------------------------+
double CPullbackRecoveryAnalyzer::CalculateFibonacciRetracement(double high, double low, double current)
{
   double move = high - low;
   if(move <= 0) return 0;
   
   double retracement = 0;
   if(current < high && current > low)
   {
      retracement = ((high - current) / move) * 100.0;
   }
   
   return retracement;
}

//+------------------------------------------------------------------+
//| Find Crossover Start                                              |
//+------------------------------------------------------------------+
int CPullbackRecoveryAnalyzer::FindCrossoverStart(int maxBars)
{
   double fastLoc2[], slowLoc2[];
   ArraySetAsSeries(fastLoc2, true);
   ArraySetAsSeries(slowLoc2, true);
   
   if(CopyBuffer(m_fastEMAHandle, 0, 0, maxBars, fastLoc2) <= 0) return 0;
   if(CopyBuffer(m_slowEMAHandle, 0, 0, maxBars, slowLoc2) <= 0) return 0;
   
   // Find when crossover happened (fast crossed below/above slow)
   bool wasAbove = (fastLoc2[0] > slowLoc2[0]);
   
   for(int i = 1; i < maxBars; i++)
   {
      bool isAbove = (fastLoc2[i] > slowLoc2[i]);
      if(wasAbove != isAbove)
      {
         return i; // Crossover happened at bar i
      }
   }
   
   return maxBars; // No crossover found in range
}

//+------------------------------------------------------------------+
//| Calculate Recovery Speed                                          |
//+------------------------------------------------------------------+
double CPullbackRecoveryAnalyzer::CalculateRecoverySpeed(int recoveryBars, double retracementDepth)
{
   if(recoveryBars <= 0 || retracementDepth <= 0) return 0;
   
   // Recovery speed = retracement depth / bars to recover
   // Normalized to 0-1 scale
   double speed = retracementDepth / (recoveryBars * 10.0);
   
   return MathMax(0, MathMin(1, speed));
}

//+------------------------------------------------------------------+
//| Is Shallow Crossover                                              |
//+------------------------------------------------------------------+
bool CPullbackRecoveryAnalyzer::IsShallowCrossover(int duration)
{
   return (duration < 3);
}

//+------------------------------------------------------------------+
//| Is Deep Crossover                                                 |
//+------------------------------------------------------------------+
bool CPullbackRecoveryAnalyzer::IsDeepCrossover(int duration)
{
   return (duration > 5);
}
//+------------------------------------------------------------------+

