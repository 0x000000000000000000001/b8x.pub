module Inter.Ui.Mod.Input.HandleQuery
  ( handleQuery
  ) where

import Proem

import Data.Maybe (Maybe(..))
import Data.Traversable (for_)
import Effect.Ref as Ref
import Halogen (getHTMLElementRef, gets, kill, modify_)
import Inter.Ui.Mod.Input.Type.InputM (InputM)
import Inter.Ui.Mod.Input.Type.Query (Query(..))
import Inter.Ui.Mod.Input.Util (ref)
import Inter.Ui.Type.ControlledState (ControlledState(..))
import Web.HTML.HTMLElement (focus)
import Web.HTML.HTMLInputElement as HTMLInputElement

handleQuery :: ∀ a. Query a -> InputM (Maybe a)
handleQuery = case _ of
  Focus next -> do
    maybeEl <- getHTMLElementRef ref
    for_ maybeEl \el -> ʌ $ focus el

    η (Just next)

  SetValue newVal next -> do
    mDebounceRef <- gets _.debounceFork
    for_ mDebounceRef \dRef -> do
      mForkId <- ʌ $ Ref.read dRef
      for_ mForkId \fid -> do
        kill fid
        ʌ $ Ref.write Nothing dRef

    modify_ \st -> st
      { value = case st.value of
          Controlled _ -> Controlled newVal
          Uncontrolled _ -> Uncontrolled newVal
      }

    maybeEl <- getHTMLElementRef ref
    for_ (maybeEl >>= HTMLInputElement.fromHTMLElement) \inputEl ->
      ʌ $ HTMLInputElement.setValue newVal inputEl

    η (Just next)
