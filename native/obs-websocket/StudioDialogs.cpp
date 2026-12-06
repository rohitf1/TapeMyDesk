// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#include "StudioDialogs.h"
#include <QAbstractButton>
#include <QApplication>
#include <QComboBox>
#include <QDialog>
#include <QDoubleSpinBox>
#include <QLabel>
#include <QLineEdit>
#include <QListWidget>
#include <QPlainTextEdit>
#include <QPointer>
#include <QSlider>
#include <QSpinBox>
#include <QTabBar>
#include <QTextEdit>
#include <QUuid>

namespace {
using Json = nlohmann::json;
QString ControlId(QObject *object)
{
	const char *key = "studioControlWidgetId";
	QString id = object->property(key).toString();
	if (id.isEmpty()) {
		id = QUuid::createUuid().toString(QUuid::WithoutBraces);
		object->setProperty(key, id);
	}
	return id;
}

Json Describe(QWidget *widget)
{
	Json row;
	if (auto button = qobject_cast<QAbstractButton *>(widget)) {
		row = {{"kind","button"},{"label",button->text().toStdString()},{"checkable",button->isCheckable()},
			{"checked",button->isChecked()}};
	} else if (auto combo = qobject_cast<QComboBox *>(widget)) {
		row = {{"kind","choice"},{"index",combo->currentIndex()},{"choices",Json::array()}};
		for (int i = 0; i < combo->count(); ++i) row["choices"].push_back(combo->itemText(i).toStdString());
	} else if (auto tabs = qobject_cast<QTabBar *>(widget)) {
		row = {{"kind","tab"},{"index",tabs->currentIndex()},{"choices",Json::array()}};
		for (int i = 0; i < tabs->count(); ++i) row["choices"].push_back(tabs->tabText(i).toStdString());
	} else if (auto list = qobject_cast<QListWidget *>(widget)) {
		row = {{"kind","list"},{"index",list->currentRow()},{"choices",Json::array()}};
		for (int i = 0; i < list->count(); ++i) row["choices"].push_back(list->item(i)->text().toStdString());
	} else if (auto spin = qobject_cast<QSpinBox *>(widget)) {
		row = {{"kind","number"},{"value",spin->value()},{"min",spin->minimum()},{"max",spin->maximum()}};
	} else if (auto spin = qobject_cast<QDoubleSpinBox *>(widget)) {
		row = {{"kind","number"},{"value",spin->value()},{"min",spin->minimum()},{"max",spin->maximum()}};
	} else if (auto slider = qobject_cast<QSlider *>(widget)) {
		row = {{"kind","number"},{"value",slider->value()},{"min",slider->minimum()},{"max",slider->maximum()}};
	} else if (auto line = qobject_cast<QLineEdit *>(widget)) {
		if (qobject_cast<QAbstractSpinBox *>(line->parentWidget())) return nullptr;
		row = {{"kind","text"},{"readOnly",line->isReadOnly()},{"label",line->placeholderText().toStdString()}};
		if (line->echoMode() == QLineEdit::Normal) row["value"] = line->text().toStdString();
	} else if (auto plain = qobject_cast<QPlainTextEdit *>(widget)) {
		row = {{"kind","text"},{"readOnly",plain->isReadOnly()}};
	} else if (auto rich = qobject_cast<QTextEdit *>(widget)) {
		row = {{"kind","text"},{"readOnly",rich->isReadOnly()}};
	} else if (auto label = qobject_cast<QLabel *>(widget)) {
		if (label->text().isEmpty()) return nullptr;
		row = {{"kind","label"},{"label",label->text().toStdString()}};
	} else return nullptr;

	row["id"] = ControlId(widget).toStdString();
	row["name"] = widget->objectName().toStdString();
	row["accessibleName"] = widget->accessibleName().toStdString();
	row["enabled"] = widget->isEnabled();
	return row;
}

void Change(QWidget *widget, const Json &row, obs_data_t *args)
{
	if (!widget->isEnabled() || row.value("readOnly", false))
		throw std::runtime_error("Control is disabled or read-only.");
	std::string action = obs_data_get_string(args,"action");
	const auto kind = row.at("kind").get<std::string>();
	if (kind == "button" && action == "click") {
		// Some clicks open a modal dialog. Queue the action so the RPC response can return.
		auto button = qobject_cast<QAbstractButton *>(widget);
		QMetaObject::invokeMethod(button, &QAbstractButton::click, Qt::QueuedConnection);
	} else if (action == "choose" && row.contains("choices")) {
		auto index = obs_data_get_int(args,"index");
		if (!obs_data_has_user_value(args,"index") || index < 0 || static_cast<size_t>(index) >= row["choices"].size())
			throw std::runtime_error("Provide a valid index from the choices list.");
		if (auto combo = qobject_cast<QComboBox *>(widget)) {
			if (!(combo->model()->flags(combo->model()->index((int)index,combo->modelColumn(),combo->rootModelIndex())) & Qt::ItemIsEnabled))
				throw std::runtime_error("Choice disabled.");
			combo->setCurrentIndex((int)index);
			emit combo->activated((int)index);
		} else if (auto tabs = qobject_cast<QTabBar *>(widget)) {
			if (!tabs->isTabEnabled((int)index)) throw std::runtime_error("Tab disabled.");
			tabs->setCurrentIndex((int)index);
		} else if (auto list = qobject_cast<QListWidget *>(widget)) {
			if (!(list->item((int)index)->flags() & Qt::ItemIsEnabled)) throw std::runtime_error("Item disabled.");
			list->setCurrentRow((int)index);
		}
	} else if (kind == "number" && action == "setNumber" && obs_data_has_user_value(args,"number")) {
		double n = obs_data_get_double(args,"number");
		if (n < row["min"].get<double>() || n > row["max"].get<double>()) throw std::runtime_error("Number outside control range.");
		if (!qobject_cast<QDoubleSpinBox *>(widget) && n != std::trunc(n)) throw std::runtime_error("Control requires an integer.");
		if (auto spin = qobject_cast<QSpinBox *>(widget)) spin->setValue((int)n);
		else if (auto spin = qobject_cast<QDoubleSpinBox *>(widget)) spin->setValue(n);
		else qobject_cast<QSlider *>(widget)->setValue((int)n);
	} else if (kind == "text" && action == "setText" && obs_data_has_user_value(args,"text")) {
		auto text = QString::fromUtf8(obs_data_get_string(args,"text"));
		if (auto line = qobject_cast<QLineEdit *>(widget)) {
			line->setText(text);
			emit line->textEdited(text);
			emit line->editingFinished();
		} else if (auto plain = qobject_cast<QPlainTextEdit *>(widget)) plain->setPlainText(text);
		else qobject_cast<QTextEdit *>(widget)->setPlainText(text);
	} else throw std::runtime_error("Action and required value must match the control kind.");
}
} // namespace

nlohmann::json StudioDialogs(const std::string &operation, obs_data_t *args)
{
	Json windows = Json::array();
	auto modal = QApplication::activeModalWidget();
	for (auto top : QApplication::topLevelWidgets()) {
		if (!top->isVisible() || !qobject_cast<QDialog *>(top)) continue;
		Json window = {{"id",ControlId(top).toStdString()},{"title",top->windowTitle().toStdString()},
			{"available",!modal || top == modal},{"controls",Json::array()}};
		for (auto widget : top->findChildren<QWidget *>()) {
			if (widget->window() != top || !widget->isVisible()) continue;
			auto row = Describe(widget);
			if (row.is_null()) continue;
			if (operation == "SetDialogControl" && row["id"] == obs_data_get_string(args,"id")) {
				if (modal && modal != top) throw std::runtime_error("Another modal dialog is in front.");
				Change(widget,row,args);
				return {{"dispatched",true}};
			}
			if (operation == "ListDialogControls") window["controls"].push_back(std::move(row));
		}
		windows.push_back(std::move(window));
	}
	if (operation == "SetDialogControl") throw std::runtime_error("Control unavailable. Inspect visible dialogs again.");
	return {{"dialogs",windows}};
}
