import importlib.util
from pathlib import Path
import unittest

module_path=Path(__file__).with_name('Fix-RazorActionVisibility.py')
spec=importlib.util.spec_from_file_location('visibility',module_path)
visibility=importlib.util.module_from_spec(spec)
spec.loader.exec_module(visibility)

class RazorVisibilityTests(unittest.TestCase):
    def test_restricts_authorization_to_actual_razor_condition(self):
        source='<MudIconButton Visible="@(CanUpdate && !row.Autorizado)" OnClick="@(() => Autorizar(row))" />'
        result,count=visibility.convert(source)
        self.assertEqual(1,count)
        self.assertIn('@if (CanUpdate && !row.Autorizado)',result)
        self.assertNotIn('Visible=',result)
        self.assertIn('OnClick="@(() => Autorizar(row))"',result)

    def test_preserves_quoted_workflow_action_and_button_content(self):
        source='<MudButton OnClick="@(() => Workflow(row, "autorizar"))" Visible="@CanAuthorize"><MudIcon />Autorizar</MudButton>'
        result,count=visibility.convert(source)
        self.assertEqual(1,count)
        self.assertIn('@if (CanAuthorize)',result)
        self.assertIn('Workflow(row, "autorizar")',result)
        self.assertIn('<MudIcon />Autorizar</MudButton>',result)

    def test_keeps_native_dialog_overlay_badge_and_application_visibility(self):
        source='<MudDialog @bind-Visible="open"><MudOverlay Visible="@Loading" /><MudBadge Visible="@pending" /><GridActionButton Visible="@CanUpdate" /></MudDialog>'
        self.assertEqual((source,0),visibility.convert(source))

    def test_repeated_conversion_has_no_effect(self):
        first,count=visibility.convert('<MudButton Visible="false">No acceso</MudButton>')
        self.assertEqual((first,0),visibility.convert(first))

    def test_no_application_button_uses_unsupported_visible_attribute(self):
        violations=[]
        for path in (visibility.ROOT/'FrontEnd/EG.Web').rglob('*.razor'):
            _,count=visibility.convert(path.read_text(encoding='utf-8-sig'))
            if count: violations.append(str(path))
        self.assertEqual([],violations)

if __name__=='__main__': unittest.main()
