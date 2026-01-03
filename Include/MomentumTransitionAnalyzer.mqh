//+------------------------------------------------------------------+
//|                                  MomentumTransitionAnalyzer.mqh  |
//|                        Momentum Transition Indicators            |
//|                                              shashi ByteBAba LLp |
//+------------------------------------------------------------------+
#property copyright "shashi ByteBAba LLp"
#property link      "https://www.mql5.com"
#property version   "1.00"

#include "EMATouchClassifier.mqh"

//+------------------------------------------------------------------+
//| Momentum Analysis Result Structure                              |
//+------------------------------------------------------------------+
struct SMomentumAnalysis
{
   double            CrossoverMomentumScore;  // 0-100
   double            TrendResilienceIndex;    // 0-100
   double            VolumeConviction;        // 0-100
   double            PricePenetration;         // 0-100
   double            MomentumConfirmation;    // 0-100
   double            HigherTFAlignment;      // 0-100
   double            OverallScore;             // 0-100
   bool              IsStrongCrossover;        // Score > 80
   bool              IsWeakCrossover;          // Score < 40
};

//+------------------------------------------------------------------+
//| MomentumTransitionAnalyzer Class                                |
//+------------------------------------------------------------------+
class CMomentumTransitionAnalyzer
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_timeframe;
   int               m_fastEMAHandle;
   int               m_slowEMAHandle;
   int               m_rsiHandle;
   int               m_volumeHandle;
   int               m_atrHandle;
   int               m_macdHandle;
   ENUM_TIMEFRAMES   m_higherTF;
   
   // Helper methods
   double            CalculateVolumeConviction();
   double            CalculatePricePenetration();
   double            CalculateMomentumConfirmation();
   double            CalculateHigherTFAlignment(ENUM_DIRECTION trend);
   int               GetCrossoverDuration();
   double            GetCrossoverDepth();
   
public:
                     CMomentumTransitionAnalyzer();
                    ~CMomentumTransitionAnalyzer();
   
   bool              Initialize(string symbol, ENUM_TIMEFRAMES tf,
                                int fastEMAHandle, int slowEMAHandle,
                                int rsiHandle, int volumeHandle, int atrHandle,
                                int macdHandle, ENUM_TIMEFRAMES higherTF);
   
   SMomentumAnalysis CalculateCrossoverMomentum(ENUM_DIRECTION trend);
   double            CalculateTrendResilience(ENUM_DIRECTION trend);
   bool              IsStrongCrossover(ENUM_DIRECTION trend);
   bool              IsFalseCrossover(ENUM_DIRECTION trend);
};

//+------------------------------------------------------------------+
//| Constructor                                                      |
//+------------------------------------------------------------------+
CMomentumTransitionAnalyzer::CMomentumTransitionAnalyzer()
{
   m_symbol = "";
   m_timeframe = PERIOD_CURRENT;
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
CMomentumTransitionAnalyzer::~CMomentumTransitionAnalyzer()
{
   // Handles managed externally
}

//+------------------------------------------------------------------+
//| Initialize                                                       |
//+------------------------------------------------------------------+
bool CMomentumTransitionAnalyzer::Initialize(string symbol, ENUM_TIMEFRAMES tf,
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
   
   return (m_fastEMAHandle != INVALID_HANDLE && m_slowEMAHandle != INVALID_HANDLE);
}

//+------------------------------------------------------------------+
//| Calculate Crossover Momentum                                    |
//+------------------------------------------------------------------+
SMomentumAnalysis CMomentumTransitionAnalyzer::CalculateCrossoverMomentum(ENUM_DIRECTION trend)
{
   SMomentumAnalysis analysis;
   ZeroMemory(analysis);
   
   // Factor 1: Volume Conviction (30% weight)
   analysis.VolumeConviction = CalculateVolumeConviction();
   double volumeScore = analysis.VolumeConviction * 0.30;
   
   // Factor 2: Price Penetration (25% weight)
   analysis.PricePenetration = CalculatePricePenetration();
   double penetrationScore = analysis.PricePenetration * 0.25;
   
   // Factor 3: Time Duration (20% weight)
   int crossoverDuration = GetCrossoverDuration();
   double durationScore = 0;
   if(crossoverDuration > 0)
   {
      durationScore = (1.0 / crossoverDuration) * 20.0;
      durationScore = MathMin(20.0, durationScore * 3.0); // Normalize
   }
   
   // Factor 4: Momentum Confirmation (15% weight)
   analysis.MomentumConfirmation = CalculateMomentumConfirmation();
   double momentumScore = analysis.MomentumConfirmation * 0.15;
   
   // Factor 5: Higher TF Alignment (10% weight)
   analysis.HigherTFAlignment = CalculateHigherTFAlignment(trend);
   double alignmentScore = analysis.HigherTFAlignment * 0.10;
   
   // Total score
   analysis.CrossoverMomentumScore = volumeScore + penetrationScore + durationScore + momentumScore + alignmentScore;
   analysis.OverallScore = analysis.CrossoverMomentumScore;
   
   // Classification
   analysis.IsStrongCrossover = (analysis.CrossoverMomentumScore >= 80);
   analysis.IsWeakCrossover = (analysis.CrossoverMomentumScore < 40);
   
   return analysis;
}

//+------------------------------------------------------------------+
//| Calculate Trend Resilience                                       |
//+------------------------------------------------------------------+
double CMomentumTransitionAnalyzer::CalculateTrendResilience(ENUM_DIRECTION trend)
{
   // Components:
   // 1. Pullback Depth: shallower = more resilient (50 - pullback%)
   // 2. Recovery Speed: faster = more resilient (recoverySpeed × 20)
   // 3. Volume Support: higher on bounces = more resilient (volumeRatio × 15)
   // 4. EMA Stack Order: all EMAs aligned = more resilient (alignment × 15)
   
   // Get recent price data
   double high[], low[], close[];
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   
   if(CopyHigh(m_symbol, m_timeframe, 0, 20, high) <= 0) return 50.0;
   if(CopyLow(m_symbol, m_timeframe, 0, 20, low) <= 0) return 50.0;
   if(CopyClose(m_symbol, m_timeframe, 0, 20, close) <= 0) return 50.0;
   
   // Calculate pullback depth
   double originalHigh = high[ArrayMaximum(high, 0, 20)];
   double originalLow = low[ArrayMinimum(low, 0, 20)];
   double originalMove = originalHigh - originalLow;
   
   double pullbackPercent = 0;
   if(trend == DIRECTION_BULLISH)
   {
      double pullbackLow = low[ArrayMinimum(low, 0, 10)];
      pullbackPercent = ((originalHigh - pullbackLow) / originalMove) * 100.0;
   }
   else
   {
      double pullbackHigh = high[ArrayMaximum(high, 0, 10)];
      pullbackPercent = ((pullbackHigh - originalLow) / originalMove) * 100.0;
   }
   
   double pullbackScore = MathMax(0, 50.0 - pullbackPercent);
   
   // Calculate recovery speed (simplified)
   double recoverySpeed = 0.5; // Placeholder - would need recovery analysis
   double recoveryScore = recoverySpeed * 20.0;
   
   // Volume ratio
   double volBuf[];
   ArraySetAsSeries(volBuf, true);
double volumeRatio = 1.0;
   if(CopyBuffer(m_volumeHandle, 0, 0, 20, volBuf) > 0)
   {
      double avgVolume = 0;
      for(int i = 1; i < 20; i++)
      {
         avgVolume += volBuf[i];
      }
      avgVolume /= 19.0;
      if(avgVolume > 0)
         volumeRatio = volBuf[0] / avgVolume;
   }
   double volumeScore = MathMin(15.0, volumeRatio * 7.5);
   
   // EMA alignment
   double fastLoc[], slowLoc[];
   ArraySetAsSeries(fastLoc, true);
   ArraySetAsSeries(slowLoc, true);
   if(CopyBuffer(m_fastEMAHandle, 0, 0, 1, fastLoc) > 0 &&
      CopyBuffer(m_slowEMAHandle, 0, 0, 1, slowLoc) > 0)
   {
      bool aligned = false;
      if(trend == DIRECTION_BULLISH && fastLoc[0] > slowLoc[0])
         aligned = true;
      else if(trend == DIRECTION_BEARISH && fastLoc[0] < slowLoc[0])
         aligned = true;
      
      double alignmentScore = aligned ? 15.0 : 0.0;
      
      double resilience = pullbackScore + recoveryScore + volumeScore + alignmentScore;
      return MathMax(0, MathMin(100, resilience));
   }
   
   return 50.0;
}

//+------------------------------------------------------------------+
//| Is Strong Crossover                                              |
//+------------------------------------------------------------------+
bool CMomentumTransitionAnalyzer::IsStrongCrossover(ENUM_DIRECTION trend)
{
   SMomentumAnalysis analysis = CalculateCrossoverMomentum(trend);
   return analysis.IsStrongCrossover;
}

//+------------------------------------------------------------------+
//| Is False Crossover                                               |
//+------------------------------------------------------------------+
bool CMomentumTransitionAnalyzer::IsFalseCrossover(ENUM_DIRECTION trend)
{
   SMomentumAnalysis analysis = CalculateCrossoverMomentum(trend);
   return analysis.IsWeakCrossover;
}

//+------------------------------------------------------------------+
//| Calculate Volume Conviction                                      |
//+------------------------------------------------------------------+
double CMomentumTransitionAnalyzer::CalculateVolumeConviction()
{
   double volBuf[];
   ArraySetAsSeries(volBuf, true);
   if(CopyBuffer(m_volumeHandle, 0, 0, 20, volBuf) <= 0) return 50.0;
   
   double avgVolume = 0;
   for(int i = 1; i < 20; i++)
   {
      avgVolume += volBuf[i];
   }
   avgVolume /= 19.0;
   
   if(avgVolume <= 0) return 50.0;
   
   double ratio = (double)volBuf[0] / avgVolume;
   
   // >2× volume = high conviction (100)
   // 1.5-2× = moderate (75)
   // 1-1.5× = low (50)
   // <1× = very low (25)
   
   if(ratio >= 2.0)
      return 100.0;
   else if(ratio >= 1.5)
      return 75.0;
   else if(ratio >= 1.0)
      return 50.0;
   else
      return 25.0;
}

//+------------------------------------------------------------------+
//| Calculate Price Penetration                                     |
//+------------------------------------------------------------------+
double CMomentumTransitionAnalyzer::CalculatePricePenetration()
{
double fastLoc[], slowLoc[], closeLoc[];
ArraySetAsSeries(fastLoc, true);
ArraySetAsSeries(slowLoc, true);
ArraySetAsSeries(closeLoc, true);

if(CopyBuffer(m_fastEMAHandle, 0, 0, 1, fastLoc) <= 0) return 50.0;
if(CopyBuffer(m_slowEMAHandle, 0, 0, 1, slowLoc) <= 0) return 50.0;
   if(CopyClose(m_symbol, m_timeframe, 0, 1, closeLoc) <= 0) return 50.0;
   
   double localATR[];
   ArraySetAsSeries(localATR, true);
   if(CopyBuffer(m_atrHandle, 0, 0, 1, localATR) <= 0) return 50.0;
   
double emaValue = slowLoc[0];
double penetration = MathAbs(closeLoc[0] - emaValue);
   
   if(localATR[0] <= 0) return 50.0;
   
   double penetrationRatio = penetration / localATR[0];
   
   // Deeper penetration = stronger signal
   // Normalized to 0-100
   double score = MathMin(100.0, penetrationRatio * 50.0);
   
   return score;
}

//+------------------------------------------------------------------+
//| Calculate Momentum Confirmation                                 |
//+------------------------------------------------------------------+
double CMomentumTransitionAnalyzer::CalculateMomentumConfirmation()
{
   double localRSI[];
   ArraySetAsSeries(localRSI, true);
   if(CopyBuffer(m_rsiHandle, 0, 0, 2, localRSI) <= 0) return 50.0;
   
   // RSI change
   double rsiChange = MathAbs(localRSI[0] - localRSI[1]);
   double rsiScore = MathMin(50.0, rsiChange * 2.0);
   
   // MACD alignment (if available)
   double macdScore = 50.0;
   if(m_macdHandle != INVALID_HANDLE)
   {
      double macdMain[], macdSignal[];
      ArraySetAsSeries(macdMain, true);
      ArraySetAsSeries(macdSignal, true);
      
      if(CopyBuffer(m_macdHandle, 0, 0, 1, macdMain) > 0 &&
         CopyBuffer(m_macdHandle, 1, 0, 1, macdSignal) > 0)
      {
         bool aligned = ((macdMain[0] > macdSignal[0] && macdMain[0] > 0) ||
                        (macdMain[0] < macdSignal[0] && macdMain[0] < 0));
         macdScore = aligned ? 50.0 : 0.0;
      }
   }
   
   return (rsiScore + macdScore) / 2.0;
}

//+------------------------------------------------------------------+
//| Calculate Higher TF Alignment                                   |
//+------------------------------------------------------------------+
double CMomentumTransitionAnalyzer::CalculateHigherTFAlignment(ENUM_DIRECTION trend)
{
   // Placeholder - would need higher TF EMA handles
   // In full implementation, check if higher TF EMAs are aligned with trend
   return 50.0; // Neutral
}

//+------------------------------------------------------------------+
//| Get Crossover Duration                                           |
//+------------------------------------------------------------------+
int CMomentumTransitionAnalyzer::GetCrossoverDuration()
{
   double fastLoc[], slowLoc[];
   ArraySetAsSeries(fastLoc, true);
   ArraySetAsSeries(slowLoc, true);
   
   if(CopyBuffer(m_fastEMAHandle, 0, 0, 20, fastLoc) <= 0) return 0;
   if(CopyBuffer(m_slowEMAHandle, 0, 0, 20, slowLoc) <= 0) return 0;
   
   bool currentAbove = (fastLoc[0] > slowLoc[0]);
   
   for(int i = 1; i < 20; i++)
   {
      bool wasAbove = (fastLoc[i] > slowLoc[i]);
      if(wasAbove != currentAbove)
      {
         return i; // Crossover happened i bars ago
      }
   }
   
   return 20; // No crossover in range
}

//+------------------------------------------------------------------+
//| Get Crossover Depth                                              |
//+------------------------------------------------------------------+
double CMomentumTransitionAnalyzer::GetCrossoverDepth()
{
   double fastLoc[], slowLoc[];
   ArraySetAsSeries(fastLoc, true);
   ArraySetAsSeries(slowLoc, true);
   
   if(CopyBuffer(m_fastEMAHandle, 0, 0, 10, fastLoc) <= 0) return 0;
   if(CopyBuffer(m_slowEMAHandle, 0, 0, 10, slowLoc) <= 0) return 0;
   
   double maxSeparation = 0;
   for(int i = 0; i < 10; i++)
   {
      double separation = MathAbs(fastLoc[i] - slowLoc[i]);
      if(separation > maxSeparation)
         maxSeparation = separation;
   }
   
   return maxSeparation;
}
//+------------------------------------------------------------------+

