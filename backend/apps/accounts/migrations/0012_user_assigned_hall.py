from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0011_coordinatorpermissionconfig'),
    ]

    operations = [
        migrations.AddField(
            model_name='user',
            name='assigned_hall',
            field=models.ForeignKey(
                blank=True,
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                related_name='assigned_invigilators',
                to='accounts.examhall',
            ),
        ),
    ]
